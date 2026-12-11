-- FT-046: save_activity_feedback on a fresh child, as the newest parent who
-- gave child-data consent, rolled back. Run after the migration. Raises on
-- the first failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner uuid;
    v_child uuid := gen_random_uuid();
    v_act   uuid;
    v_sess  uuid;
    v_open  uuid;
    v_row   record;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);

    PERFORM create_child_profile(v_child, 'Feedbacktest',
        (current_date - interval '3 years')::date, 'girl', 'mother');
    SELECT id INTO v_act FROM activities WHERE status = 'published' LIMIT 1;
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_act);
    PERFORM complete_activity_session(v_sess);

    -- 1. One answer saves on its own.
    SELECT * INTO v_row FROM save_activity_feedback(v_sess, p_difficulty => 'just_right');
    IF v_row.difficulty <> 'just_right' OR v_row.engagement IS NOT NULL THEN
        RAISE EXCEPTION 'first answer: %', v_row;
    END IF;

    -- 2. The other answer keeps the first.
    SELECT * INTO v_row FROM save_activity_feedback(v_sess, p_engagement => 'high');
    IF v_row.difficulty <> 'just_right' OR v_row.engagement <> 'high' THEN
        RAISE EXCEPTION 'second answer: %', v_row;
    END IF;

    -- 3. A later tap changes an answer; still one row.
    SELECT * INTO v_row FROM save_activity_feedback(v_sess, p_difficulty => 'too_difficult');
    IF v_row.difficulty <> 'too_difficult' OR v_row.engagement <> 'high'
       OR (SELECT count(*) FROM activity_feedback
           WHERE activity_session_id = v_sess) <> 1 THEN
        RAISE EXCEPTION 'changed answer: %', v_row;
    END IF;

    -- 4. Unknown values and an empty call are refused.
    BEGIN
        PERFORM save_activity_feedback(v_sess, p_difficulty => 'challenging');
        RAISE EXCEPTION 'an unknown difficulty saved';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM save_activity_feedback(v_sess, p_engagement => 'meh');
        RAISE EXCEPTION 'an unknown engagement saved';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM save_activity_feedback(v_sess);
        RAISE EXCEPTION 'an empty answer saved';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    -- 5. A session that isn't finished can't take answers.
    SELECT session_id INTO v_open FROM start_activity_session(v_child, v_act);
    BEGIN
        PERFORM save_activity_feedback(v_open, p_engagement => 'low');
        RAISE EXCEPTION 'an open session took answers';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    -- 6. Unknown session.
    BEGIN
        PERFORM save_activity_feedback(gen_random_uuid(), p_engagement => 'low');
        RAISE EXCEPTION 'an unknown session took answers';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;

    -- 7. Another parent can't answer.
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
    BEGIN
        PERFORM save_activity_feedback(v_sess, p_engagement => 'low');
        RAISE EXCEPTION 'another parent answered';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;

    -- 8. Signed out is refused.
    PERFORM set_config('request.jwt.claims', '{}', true);
    BEGIN
        PERFORM save_activity_feedback(v_sess, p_engagement => 'low');
        RAISE EXCEPTION 'signed out answered';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    RAISE NOTICE 'save_activity_feedback: all checks passed';
END $$;

ROLLBACK;
