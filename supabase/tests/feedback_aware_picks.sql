-- FT-047: feedback-aware picks on a fresh child, as the newest parent who
-- gave child-data consent, rolled back. Run after the migration. Raises on
-- the first failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner   uuid;
    v_child   uuid := gen_random_uuid();
    v_age     integer := 36;
    v_doms    text[] := ARRAY['fine_motor', 'gross_motor', 'daily_living', 'sensory'];
    v_lvls    text[] := ARRAY[NULL, NULL, NULL, NULL];
    v_fm_easy uuid;
    v_fm_mod  uuid;
    v_gm_hard uuid;
    v_dl_mod  uuid;
    v_sess    uuid;
    v_t       integer[];
    v_ans     text[];
    v_a       text;
    v_b       text;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
    PERFORM create_child_profile(v_child, 'Feedbackpicks',
        (current_date - interval '3 years')::date, 'girl', 'mother');

    SELECT id INTO v_fm_easy FROM activities WHERE status = 'published'
      AND domain_code = 'fine_motor' AND difficulty = 'easy'
      AND v_age BETWEEN age_min_months AND age_max_months LIMIT 1;
    SELECT id INTO v_fm_mod FROM activities WHERE status = 'published'
      AND domain_code = 'fine_motor' AND difficulty = 'moderate'
      AND v_age BETWEEN age_min_months AND age_max_months LIMIT 1;
    SELECT id INTO v_gm_hard FROM activities WHERE status = 'published'
      AND domain_code = 'gross_motor' AND difficulty = 'challenging'
      AND v_age BETWEEN age_min_months AND age_max_months LIMIT 1;
    SELECT id INTO v_dl_mod FROM activities WHERE status = 'published'
      AND domain_code = 'daily_living' AND difficulty = 'moderate'
      AND v_age BETWEEN age_min_months AND age_max_months LIMIT 1;
    IF v_fm_easy IS NULL OR v_fm_mod IS NULL OR v_gm_hard IS NULL OR v_dl_mod IS NULL THEN
        RAISE EXCEPTION 'test needs easy+moderate fine motor, challenging gross motor and moderate daily living at 36 months';
    END IF;

    -- 1. No answers: no targets, and the picks are the same as before.
    SELECT ft.targets, ft.answers INTO v_t, v_ans
    FROM feedback_targets(v_child, v_doms, v_lvls, current_date) ft;
    IF v_t IS DISTINCT FROM ARRAY[NULL, NULL, NULL, NULL]::integer[] THEN
        RAISE EXCEPTION 'targets without answers: %', v_t;
    END IF;
    SELECT string_agg(activity_key, ' ' ORDER BY slot) INTO v_a
    FROM pick_activities(v_age, v_doms, v_lvls, 3, NULL, 's', 5);
    SELECT string_agg(activity_key, ' ' ORDER BY slot) INTO v_b
    FROM pick_activities(v_age, v_doms, v_lvls, 3, NULL, 's', 5, v_t);
    IF v_a IS DISTINCT FROM v_b THEN
        RAISE EXCEPTION 'empty targets changed the picks';
    END IF;

    -- 2. Answers move each area's target.
    --    fine motor: easy felt too easy -> 2; an older just-right is ignored
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_fm_mod);
    PERFORM complete_activity_session(v_sess);
    PERFORM save_activity_feedback(v_sess, p_difficulty => 'just_right');
    UPDATE activity_sessions SET completed_at = now() - interval '2 hours' WHERE id = v_sess;
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_fm_easy);
    PERFORM complete_activity_session(v_sess);
    PERFORM save_activity_feedback(v_sess, p_difficulty => 'too_easy');
    --    gross motor: challenging felt too hard -> 1 (2, but never above Emerging's 1)
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_gm_hard);
    PERFORM complete_activity_session(v_sess);
    PERFORM save_activity_feedback(v_sess, p_difficulty => 'too_difficult');
    --    daily living: moderate felt just right -> 2
    SELECT session_id INTO v_sess FROM start_activity_session(v_child, v_dl_mod);
    PERFORM complete_activity_session(v_sess);
    PERFORM save_activity_feedback(v_sess, p_difficulty => 'just_right');
    --    sensory: no answers -> none

    SELECT ft.targets, ft.answers INTO v_t, v_ans
    FROM feedback_targets(v_child, v_doms, v_lvls, current_date) ft;
    IF v_t IS DISTINCT FROM ARRAY[2, 1, 2, NULL]::integer[]
       OR v_ans IS DISTINCT FROM ARRAY['too_easy', 'too_difficult', 'just_right', NULL] THEN
        RAISE EXCEPTION 'targets % answers %', v_t, v_ans;
    END IF;

    --    a higher stage is never lowered by "too easy", nor raised by "too hard"
    SELECT ft.targets INTO v_t
    FROM feedback_targets(v_child, v_doms,
                          ARRAY['Consistent', 'Emerging', 'Consistent', NULL], current_date) ft;
    IF v_t[1] <> 3 OR v_t[2] <> 1 OR v_t[3] <> 2 THEN
        RAISE EXCEPTION 'stage bounds: %', v_t;
    END IF;

    --    answers older than 28 days stop counting
    UPDATE activity_sessions SET completed_at = now() - interval '40 days'
    WHERE child_id = v_child AND activity_id = v_dl_mod;
    SELECT ft.targets INTO v_t FROM feedback_targets(v_child, v_doms, v_lvls, current_date) ft;
    IF v_t[3] IS NOT NULL THEN
        RAISE EXCEPTION 'a 40-day-old answer still counted: %', v_t;
    END IF;

    -- 3. A target picks the closest difficulty first.
    IF (SELECT a.difficulty FROM pick_activities(v_age, ARRAY['fine_motor'], ARRAY[NULL],
                                                 3, NULL, 's', 1, ARRAY[3]) p
        JOIN activities a ON a.id = p.activity_id) <> 'challenging'
       AND EXISTS (SELECT 1 FROM activities WHERE status = 'published'
                   AND domain_code = 'fine_motor' AND difficulty = 'challenging'
                   AND v_age BETWEEN age_min_months AND age_max_months) THEN
        RAISE EXCEPTION 'target 3 did not pick a challenging activity first';
    END IF;

    -- 4. The day's plan uses it and says why.
    INSERT INTO child_priorities (child_id, domain_code, rank, source)
    VALUES (v_child, 'fine_motor', 1, 'caregiver_selected'),
           (v_child, 'gross_motor', 2, 'caregiver_selected'),
           (v_child, 'daily_living', 3, 'caregiver_selected');
    PERFORM * FROM recommend_activities(v_child, current_date);
    IF EXISTS (SELECT 1 FROM activity_recommendations r
               WHERE r.child_id = v_child AND r.status = 'active'
                 AND r.domain_code = 'fine_motor'
                 AND r.reason_text IS DISTINCT FROM
                     'A little harder: the last activity in this area felt too easy.')
       OR NOT EXISTS (SELECT 1 FROM activity_recommendations r
                      WHERE r.child_id = v_child AND r.status = 'active'
                        AND r.domain_code = 'gross_motor'
                        AND r.reason_text LIKE 'A little easier:%') THEN
        RAISE EXCEPTION 'plan reasons: %', (SELECT string_agg(r.domain_code || '=' ||
            coalesce(r.reason_text, '-'), '; ') FROM activity_recommendations r
            WHERE r.child_id = v_child AND r.status = 'active');
    END IF;
    IF EXISTS (SELECT 1 FROM activity_recommendations r JOIN activities a ON a.id = r.activity_id
               WHERE r.child_id = v_child AND r.status = 'active'
                 AND r.domain_code = 'fine_motor' AND a.difficulty = 'easy')
       AND EXISTS (SELECT 1 FROM activities a WHERE a.status = 'published'
                   AND a.domain_code = 'fine_motor' AND a.difficulty = 'moderate'
                   AND a.id <> v_fm_mod
                   AND v_age BETWEEN a.age_min_months AND a.age_max_months) THEN
        RAISE EXCEPTION 'fine motor stayed easy after "too easy"';
    END IF;

    -- 5. Scores are untouched.
    IF EXISTS (SELECT 1 FROM assessments WHERE child_id = v_child) THEN
        RAISE EXCEPTION 'feedback made an assessment';
    END IF;

    RAISE NOTICE 'feedback_aware_picks: all checks passed';
END $$;

ROLLBACK;
