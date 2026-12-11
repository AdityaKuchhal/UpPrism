-- FT-043: start_activity_session on a fresh child, as the newest parent who
-- gave child-data consent, rolled back. Run after the migration. Raises on
-- the first failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner uuid;
    v_child uuid := gen_random_uuid();
    v_act   uuid;
    v_other uuid;
    v_rec   uuid;
    v_first record;
    v_again record;
    v_fresh record;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);

    PERFORM create_child_profile(v_child, 'Sessiontest',
        (current_date - interval '3 years')::date, 'girl', 'mother');

    SELECT id INTO v_act FROM activities WHERE status = 'published' LIMIT 1;
    SELECT id INTO v_other FROM activities
    WHERE status = 'published' AND id <> v_act LIMIT 1;
    INSERT INTO activity_recommendations (child_id, activity_id, domain_code,
        reason_code, source, status, recommended_for_date)
    SELECT v_child, a.id, a.domain_code, 'priority_domain', 'rules', 'active',
           current_date
    FROM activities a WHERE a.id = v_act
    RETURNING id INTO v_rec;

    -- 1. First start opens a session with child, activity, time and starter.
    SELECT * INTO v_first FROM start_activity_session(v_child, v_act);
    IF v_first.resumed OR v_first.activity_id <> v_act OR v_first.started_at IS NULL
       OR NOT EXISTS (SELECT 1 FROM activity_sessions s
                      WHERE s.id = v_first.session_id AND s.status = 'started'
                        AND s.performed_by_user_id = v_owner) THEN
        RAISE EXCEPTION 'first start: %', v_first;
    END IF;

    -- 2. A repeat tap returns the same session and fills in the pick.
    SELECT * INTO v_again FROM start_activity_session(v_child, v_act, v_rec);
    IF NOT v_again.resumed OR v_again.session_id <> v_first.session_id
       OR v_again.recommendation_id IS DISTINCT FROM v_rec THEN
        RAISE EXCEPTION 'repeat start: %', v_again;
    END IF;
    IF (SELECT count(*) FROM activity_sessions WHERE child_id = v_child) <> 1 THEN
        RAISE EXCEPTION 'repeat start made a second session';
    END IF;

    -- 3. A pick for another activity is refused.
    BEGIN
        PERFORM start_activity_session(v_child, v_other, v_rec);
        RAISE EXCEPTION 'a mismatched pick was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    -- 4. Unknown or unpublished activities are refused.
    BEGIN
        PERFORM start_activity_session(v_child, gen_random_uuid());
        RAISE EXCEPTION 'an unknown activity was started';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;
    IF EXISTS (SELECT 1 FROM activities WHERE status <> 'published') THEN
        BEGIN
            PERFORM start_activity_session(v_child,
                (SELECT id FROM activities WHERE status <> 'published' LIMIT 1));
            RAISE EXCEPTION 'an unpublished activity was started';
        EXCEPTION WHEN no_data_found THEN NULL;
        END;
    END IF;

    -- 5. A session left open from an earlier day is closed, a new one opens.
    UPDATE activity_sessions SET started_at = now() - interval '13 hours'
    WHERE id = v_first.session_id;
    SELECT * INTO v_fresh FROM start_activity_session(v_child, v_act);
    IF v_fresh.resumed OR v_fresh.session_id = v_first.session_id
       OR (SELECT status FROM activity_sessions WHERE id = v_first.session_id)
          <> 'abandoned' THEN
        RAISE EXCEPTION 'stale session: %', v_fresh;
    END IF;

    -- 6. Another parent can't start one.
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
    BEGIN
        PERFORM start_activity_session(v_child, v_act);
        RAISE EXCEPTION 'another parent started a session';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;

    -- 7. Signed out is refused.
    PERFORM set_config('request.jwt.claims', '{}', true);
    BEGIN
        PERFORM start_activity_session(v_child, v_act);
        RAISE EXCEPTION 'signed out started a session';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    RAISE NOTICE 'start_activity_session: all checks passed';
END $$;

ROLLBACK;
