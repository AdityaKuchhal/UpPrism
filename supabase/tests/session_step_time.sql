-- FT-045 follow-up: step time as the duration, on a fresh child, as the
-- newest parent who gave child-data consent, rolled back. Run after the
-- migration. Raises on the first failure; otherwise ends with
-- "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner uuid;
    v_child uuid := gen_random_uuid();
    v_act   uuid;
    v_sess  uuid;
    v_r     record;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
    PERFORM create_child_profile(v_child, 'Steptimetest',
        (current_date - interval '3 years')::date, 'girl', 'mother');
    SELECT id INTO v_act FROM activities WHERE status = 'published' LIMIT 1;

    -- 1. Opened 3 hours ago, 245 s on the steps: the duration is 245.
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_act);
    UPDATE activity_sessions SET started_at = now() - interval '3 hours' WHERE id = v_sess;
    SELECT * INTO v_r FROM complete_activity_session(v_sess, 245);
    IF v_r.duration_seconds <> 245 OR v_r.already_completed THEN
        RAISE EXCEPTION 'step time: % %', v_r.duration_seconds, v_r.already_completed;
    END IF;
    IF (SELECT active_seconds FROM activity_sessions WHERE id = v_sess) <> 245 THEN
        RAISE EXCEPTION 'step time not saved';
    END IF;

    -- 2. Finishing again keeps the first time.
    SELECT * INTO v_r FROM complete_activity_session(v_sess, 999);
    IF v_r.duration_seconds <> 245 OR NOT v_r.already_completed THEN
        RAISE EXCEPTION 'second finish changed it: %', v_r.duration_seconds;
    END IF;

    -- 3. Never more than the time since it started.
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_act);
    UPDATE activity_sessions SET started_at = now() - interval '2 minutes' WHERE id = v_sess;
    SELECT * INTO v_r FROM complete_activity_session(v_sess, 100000);
    IF v_r.duration_seconds NOT BETWEEN 119 AND 121 THEN
        RAISE EXCEPTION 'cap: %', v_r.duration_seconds;
    END IF;

    -- 4. Without step time (an older app), start to finish as before.
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_act);
    UPDATE activity_sessions SET started_at = now() - interval '9 minutes' WHERE id = v_sess;
    SELECT * INTO v_r FROM complete_activity_session(v_sess);
    IF v_r.duration_seconds NOT BETWEEN 539 AND 541 THEN
        RAISE EXCEPTION 'no step time: %', v_r.duration_seconds;
    END IF;

    -- 5. Negative step time is refused.
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_act);
    BEGIN
        PERFORM complete_activity_session(v_sess, -1);
        RAISE EXCEPTION 'negative step time was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
END $$;

ROLLBACK;
