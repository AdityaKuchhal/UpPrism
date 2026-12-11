-- FT-045: complete_activity_session on a fresh child, as the newest parent
-- who gave child-data consent, rolled back. Run after the migration. Raises
-- on the first failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner  uuid;
    v_child  uuid := gen_random_uuid();
    v_act    uuid;
    v_rec    uuid;
    v_sess   uuid;
    v_first  record;
    v_again  record;
    v_scores text;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);

    PERFORM create_child_profile(v_child, 'Finishtest',
        (current_date - interval '3 years')::date, 'girl', 'mother');

    SELECT id INTO v_act FROM activities WHERE status = 'published' LIMIT 1;
    INSERT INTO activity_recommendations (child_id, activity_id, domain_code,
        reason_code, source, status, recommended_for_date)
    SELECT v_child, a.id, a.domain_code, 'priority_domain', 'rules', 'active',
           current_date
    FROM activities a WHERE a.id = v_act
    RETURNING id INTO v_rec;

    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_act, v_rec);
    UPDATE activity_sessions SET started_at = now() - interval '9 minutes'
    WHERE id = v_sess;
    SELECT string_agg(dr.id::text || dr.percentage::text, ',') INTO v_scores
    FROM domain_results dr JOIN assessments a ON a.id = dr.assessment_id
    WHERE a.child_id = v_child;

    -- 1. Finish completes it once, with a time and a duration.
    SELECT * INTO v_first FROM complete_activity_session(v_sess);
    IF v_first.already_completed OR v_first.completed_at IS NULL
       OR v_first.duration_seconds NOT BETWEEN 530 AND 560
       OR NOT EXISTS (SELECT 1 FROM activity_sessions s
                      WHERE s.id = v_sess AND s.status = 'completed'
                        AND s.completed_at = v_first.completed_at) THEN
        RAISE EXCEPTION 'first finish: %', v_first;
    END IF;

    -- 2. A repeat returns the same completion and changes nothing.
    SELECT * INTO v_again FROM complete_activity_session(v_sess);
    IF NOT v_again.already_completed
       OR v_again.completed_at <> v_first.completed_at THEN
        RAISE EXCEPTION 'repeat finish: %', v_again;
    END IF;
    IF (SELECT count(*) FROM activity_sessions
        WHERE child_id = v_child AND status = 'completed') <> 1 THEN
        RAISE EXCEPTION 'repeat finish made another completion';
    END IF;

    -- 3. The pick shows as done and stays in today's list.
    IF (SELECT status FROM activity_recommendations WHERE id = v_rec) <> 'active' THEN
        RAISE EXCEPTION 'pick row changed status';
    END IF;

    -- 4. Scores are untouched.
    IF (SELECT string_agg(dr.id::text || dr.percentage::text, ',')
        FROM domain_results dr JOIN assessments a ON a.id = dr.assessment_id
        WHERE a.child_id = v_child) IS DISTINCT FROM v_scores THEN
        RAISE EXCEPTION 'domain results changed';
    END IF;

    -- 5. A closed (abandoned) session can't be finished.
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_act);
    UPDATE activity_sessions SET status = 'abandoned' WHERE id = v_sess;
    BEGIN
        PERFORM complete_activity_session(v_sess);
        RAISE EXCEPTION 'an abandoned session was completed';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    -- 6. Unknown session.
    BEGIN
        PERFORM complete_activity_session(gen_random_uuid());
        RAISE EXCEPTION 'an unknown session was completed';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;

    -- 7. Another parent can't finish it.
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_act);
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
    BEGIN
        PERFORM complete_activity_session(v_sess);
        RAISE EXCEPTION 'another parent finished a session';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;

    -- 8. Signed out is refused.
    PERFORM set_config('request.jwt.claims', '{}', true);
    BEGIN
        PERFORM complete_activity_session(v_sess);
        RAISE EXCEPTION 'signed out finished a session';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    RAISE NOTICE 'complete_activity_session: all checks passed';
END $$;

ROLLBACK;
