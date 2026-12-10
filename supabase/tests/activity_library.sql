-- FT-035: checks for the activity library. Run in the SQL editor after both
-- migrations. Rolls everything back. Raises on the first failure; the last
-- line reads "activity_library: all checks passed" otherwise.
BEGIN;

DO $$
DECLARE
    v_id uuid;
    v_new uuid;
    v_user uuid;
BEGIN
    -- 1. The library is in: 1,494 published, seven areas (communication to come).
    IF (SELECT count(*) FROM activities WHERE status = 'published') < 1494
       OR (SELECT count(DISTINCT domain_code) FROM activities WHERE status = 'published') < 7 THEN
        RAISE EXCEPTION 'the library is not all published';
    END IF;

    -- 2. Invalid versions are refused.
    BEGIN
        INSERT INTO activities (activity_key, version, title, domain_code, target_skill,
            age_min_months, age_max_months, difficulty, duration_minutes, materials, steps,
            benefits, status)
        VALUES ('t_no_steps', 1, 'T', 'cognitive', 'S', 12, 24, 'easy', 5, '[]', '[]', 'B', 'draft');
        RAISE EXCEPTION 'no steps was accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO activities (activity_key, version, title, domain_code, target_skill,
            age_min_months, age_max_months, difficulty, duration_minutes, materials, steps,
            benefits, status)
        VALUES ('t_blank_material', 1, 'T', 'cognitive', 'S', 12, 24, 'easy', 5,
                '["cup", " "]', '["Do it."]', 'B', 'draft');
        RAISE EXCEPTION 'a blank material was accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO activities (activity_key, version, title, domain_code, target_skill,
            age_min_months, age_max_months, difficulty, duration_minutes, materials, steps,
            benefits, status)
        VALUES ('t_ages', 1, 'T', 'cognitive', 'S', 40, 24, 'easy', 5, '[]', '["Do it."]', 'B', 'draft');
        RAISE EXCEPTION 'a backwards age window was accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO activities (activity_key, version, title, domain_code, target_skill,
            age_min_months, age_max_months, difficulty, duration_minutes, materials, steps,
            benefits, status)
        VALUES ('t_long', 1, 'T', 'cognitive', 'S', 12, 24, 'easy', 500, '[]', '["Do it."]', 'B', 'draft');
        RAISE EXCEPTION 'a 500 minute activity was accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO activities (activity_key, version, title, domain_code, target_skill,
            age_min_months, age_max_months, difficulty, duration_minutes, materials, steps,
            benefits, status)
        VALUES ('Bad Key', 1, 'T', 'cognitive', 'S', 12, 24, 'easy', 5, '[]', '["Do it."]', 'B', 'draft');
        RAISE EXCEPTION 'a bad key was accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    -- 3. Published content doesn't change and can't be deleted.
    SELECT id INTO v_id FROM activities WHERE activity_key = 'ball_roll_turns_0001' AND status = 'published';
    BEGIN
        UPDATE activities SET title = 'Changed' WHERE id = v_id;
        RAISE EXCEPTION 'a published title was changed';
    EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
    END;
    BEGIN
        DELETE FROM activities WHERE id = v_id;
        RAISE EXCEPTION 'a published activity was deleted';
    EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
    END;

    -- 4. Publishing version 2 retires version 1; publishing it again is a no-op.
    INSERT INTO activities (activity_key, version, title, domain_code, target_skill,
        age_min_months, age_max_months, difficulty, duration_minutes, materials, steps,
        benefits, status)
    SELECT activity_key, 2, title, domain_code, target_skill, age_min_months, age_max_months,
           difficulty, duration_minutes, materials, steps, benefits, 'draft'
    FROM activities WHERE id = v_id;
    v_new := publish_activity('ball_roll_turns_0001', 2);
    IF publish_activity('ball_roll_turns_0001', 2) <> v_new
       OR (SELECT status FROM activities WHERE id = v_id) <> 'retired'
       OR (SELECT count(*) FROM activities
           WHERE activity_key = 'ball_roll_turns_0001' AND status = 'published') <> 1 THEN
        RAISE EXCEPTION 'publishing version 2 did not retire version 1';
    END IF;

    -- A draft left for the parent checks below.
    INSERT INTO activities (activity_key, version, title, domain_code, target_skill,
        age_min_months, age_max_months, difficulty, duration_minutes, materials, steps,
        benefits, status)
    VALUES ('t_hidden_draft', 1, 'Hidden', 'cognitive', 'S', 12, 24, 'easy', 5, '[]',
            '["Do it."]', 'B', 'draft');

    SELECT user_id INTO v_user FROM child_caregivers WHERE is_active LIMIT 1;
    IF v_user IS NULL THEN
        RAISE EXCEPTION 'no parent account to test with';
    END IF;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_user, 'role', 'authenticated')::text, true);
END;
$$;

-- 5. A parent sees published versions only and can't write or publish.
SET LOCAL ROLE authenticated;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM activities WHERE status <> 'published') THEN
        RAISE EXCEPTION 'a parent can see drafts or retired versions';
    END IF;
    IF (SELECT count(*) FROM activities) < 1494 THEN
        RAISE EXCEPTION 'a parent can''t see the published library';
    END IF;
    BEGIN
        UPDATE activities SET status = 'retired' WHERE activity_key = 'ball_roll_turns_0001';
        RAISE EXCEPTION 'a parent could change an activity';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        INSERT INTO activities (activity_key, version, title, domain_code, target_skill,
            age_min_months, age_max_months, difficulty, duration_minutes, materials, steps,
            benefits, status)
        VALUES ('t_parent', 1, 'T', 'cognitive', 'S', 12, 24, 'easy', 5, '[]',
                '["Do it."]', 'B', 'published');
        RAISE EXCEPTION 'a parent could add an activity';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM publish_activity('t_hidden_draft', 1);
        RAISE EXCEPTION 'a parent could publish';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END;
$$;

RESET ROLE;
SELECT 'activity_library: all checks passed' AS result;
ROLLBACK;
