-- SCRUM-120: a session's time is capped at three times the activity's
-- minutes in activity_history and practice_week. Fresh child, as the newest
-- parent who gave child-data consent, rolled back. Run after the migration.
-- Raises on the first failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner uuid;
    v_child uuid := gen_random_uuid();
    v_act   uuid;
    v_mins  integer;
    v_s     uuid;
    v_secs  integer;
    v_week  jsonb;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);

    PERFORM create_child_profile(v_child, 'Captest',
        (current_date - interval '3 years')::date, 'girl', 'mother');
    SELECT id, duration_minutes INTO v_act, v_mins FROM activities
    WHERE status = 'published' ORDER BY id LIMIT 1;

    -- Started hours ago, finished now, with no step time saved.
    SELECT session_id INTO v_s FROM start_activity_session(v_child, v_act);
    UPDATE activity_sessions SET started_at = now() - interval '4 hours' WHERE id = v_s;
    PERFORM complete_activity_session(v_s, NULL);
    UPDATE activity_sessions SET active_seconds = NULL WHERE id = v_s;

    SELECT duration_seconds INTO v_secs FROM activity_history(v_child);
    IF v_secs <> v_mins * 60 * 3 THEN
        RAISE EXCEPTION 'history: expected % got %', v_mins * 180, v_secs;
    END IF;

    v_week := practice_week(v_child, current_date, 0);
    IF (v_week->>'seconds')::integer <> v_mins * 60 * 3 THEN
        RAISE EXCEPTION 'week: expected % got %', v_mins * 180, v_week->>'seconds';
    END IF;

    -- A normal session is untouched.
    SELECT session_id INTO v_s FROM start_activity_session(v_child, v_act);
    UPDATE activity_sessions SET started_at = now() - interval '10 minutes' WHERE id = v_s;
    PERFORM complete_activity_session(v_s, 120);
    SELECT duration_seconds INTO v_secs FROM activity_history(v_child) LIMIT 1;
    IF v_secs <> 120 THEN
        RAISE EXCEPTION 'normal: expected 120 got %', v_secs;
    END IF;
END $$;

ROLLBACK;
