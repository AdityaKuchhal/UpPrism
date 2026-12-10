-- The whole first-run flow on the server, in the order the app calls it:
-- child profile, start the check-in, answer, submit, score, focus areas,
-- save them, today's activities. Run in the SQL editor. Signs in as the
-- newest parent who gave child-data consent, for this transaction only, and
-- rolls everything back. Raises on the first failure; the last line reads
-- "onboarding_flow: all checks passed" otherwise.
BEGIN;

DO $$
DECLARE
    v_owner   uuid;
    v_child   uuid := gen_random_uuid();
    v_a       uuid;
    v_a2      uuid;
    v_bank    uuid;
    v_scoring uuid;
    v_resumed boolean;
    v_q       record;
    v_score   smallint;
    v_answers jsonb := '{}'::jsonb;
    v_n       integer;
    v_focus   text[];
    v_got     text;
    v_ids     uuid[];
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data'
    ORDER BY uc.accepted_at DESC LIMIT 1;
    IF v_owner IS NULL THEN
        RAISE EXCEPTION 'no parent with child-data consent to test with';
    END IF;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);

    -- 1. Child profile: the child and the owner link are written together.
    PERFORM create_child_profile(v_child, 'Flowtest',
        (current_date - interval '4 years 3 months')::date, 'boy', 'mother');
    IF NOT EXISTS (SELECT 1 FROM child_caregivers
                   WHERE child_id = v_child AND user_id = v_owner AND is_active) THEN
        RAISE EXCEPTION 'child saved without an active caregiver link';
    END IF;
    BEGIN
        PERFORM create_child_profile(gen_random_uuid(), 'Tooyoung',
            (current_date - interval '3 months')::date, 'girl', 'mother');
        RAISE EXCEPTION 'a 3 month old was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    -- 2. Start the check-in; starting again resumes the same one.
    SELECT s.assessment_id, s.question_bank_version_id, s.scoring_version_id
    INTO v_a, v_bank, v_scoring FROM start_assessment(v_child) s;
    SELECT s.assessment_id, s.resumed INTO v_a2, v_resumed FROM start_assessment(v_child) s;
    IF v_a2 IS DISTINCT FROM v_a OR NOT v_resumed THEN
        RAISE EXCEPTION 'starting again made a new check-in';
    END IF;

    -- 3. The questions: one per slot for this age, across all 8 domains.
    SELECT count(*), count(DISTINCT q.domain_code) INTO v_n, v_got
    FROM assessment_questions(v_child, v_a) q WHERE q.fallback_level = 0;
    IF v_n <> 40 OR v_got::int <> 8 THEN
        RAISE EXCEPTION 'expected 40 questions over 8 domains, got % over %', v_n, v_got;
    END IF;

    -- 4. Answer every first step. Sensory and Social & Emotional "Not yet",
    -- Cognitive and Communication "Sometimes", the rest "Consistently".
    -- Communication stays off its simpler-step trigger.
    FOR v_q IN SELECT q.question_id, q.domain_code
               FROM assessment_questions(v_child, v_a) q WHERE q.fallback_level = 0 LOOP
        v_score := CASE
            WHEN v_q.domain_code IN ('sensory', 'social_emotional') THEN 0
            WHEN v_q.domain_code IN ('cognitive', 'communication') THEN 1
            ELSE 2 END;
        -- Saved twice: the second write replaces the first.
        PERFORM save_assessment_response(v_a, v_q.question_id, 2::smallint);
        PERFORM save_assessment_response(v_a, v_q.question_id, v_score);
        v_answers := v_answers || jsonb_build_object(v_q.question_id::text, v_score);
    END LOOP;
    IF (SELECT count(*) FROM assessment_responses WHERE assessment_id = v_a) <> 40 THEN
        RAISE EXCEPTION 'expected 40 saved answers, one per question';
    END IF;

    -- 5. Submit; again is a no-op; answers are locked after.
    PERFORM * FROM submit_assessment(v_a, v_bank, v_scoring, v_answers);
    IF NOT (SELECT s.already_submitted
            FROM submit_assessment(v_a, v_bank, v_scoring, v_answers) s) THEN
        RAISE EXCEPTION 'a second submit was not treated as already submitted';
    END IF;
    BEGIN
        PERFORM save_assessment_response(v_a,
            (SELECT k::uuid FROM jsonb_object_keys(v_answers) k LIMIT 1), 2::smallint);
        RAISE EXCEPTION 'an answer changed after submit';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'an answer changed%' THEN RAISE; END IF;
    END;

    -- 6. Score: 8 areas, and scoring again gives the same rows.
    SELECT string_agg(r.domain_code || ':' || r.display_level, ' ' ORDER BY r.domain_code)
    INTO v_got FROM score_assessment(v_a) r;
    IF (SELECT count(*) FROM domain_results WHERE assessment_id = v_a) <> 8 THEN
        RAISE EXCEPTION 'expected 8 domain results';
    END IF;
    IF (SELECT string_agg(r.domain_code || ':' || r.display_level, ' ' ORDER BY r.domain_code)
        FROM score_assessment(v_a) r) IS DISTINCT FROM v_got THEN
        RAISE EXCEPTION 'scoring again changed the results';
    END IF;
    IF (SELECT completed_at FROM assessments WHERE id = v_a) IS NULL THEN
        RAISE EXCEPTION 'scored check-in has no completed_at (onboarding would not move on)';
    END IF;

    -- 7. Focus areas: three, the "Not yet" areas among them.
    SELECT array_agg(s.domain_code ORDER BY s.focus_rank) INTO v_focus
    FROM suggest_priorities(v_a) s WHERE s.section = 'focus';
    IF coalesce(array_length(v_focus, 1), 0) <> 3
       OR NOT v_focus @> ARRAY['sensory', 'social_emotional'] THEN
        RAISE EXCEPTION 'focus suggestion: %', v_focus;
    END IF;

    -- 8. Build the plan: save the three, ranked in order.
    SELECT string_agg(p.domain_code || ':' || p.rank, ' ' ORDER BY p.rank) INTO v_got
    FROM save_priorities(v_a, v_focus) p;
    IF v_got <> v_focus[1] || ':1 ' || v_focus[2] || ':2 ' || v_focus[3] || ':3' THEN
        RAISE EXCEPTION 'saved focus areas: %', v_got;
    END IF;

    -- 9. Today's activities: some, all published and right for the age,
    -- and asking again today gives the same ones.
    SELECT array_agg(r.activity_id ORDER BY r.slot) INTO v_ids
    FROM recommend_activities(v_child) r;
    IF coalesce(array_length(v_ids, 1), 0) = 0 THEN
        RAISE EXCEPTION 'no activities for a 4 year old';
    END IF;
    IF EXISTS (SELECT 1 FROM activities a WHERE a.id = ANY (v_ids)
               AND (a.status <> 'published' OR 51 NOT BETWEEN a.age_min_months AND a.age_max_months)) THEN
        RAISE EXCEPTION 'an unpublished or wrong-age activity was recommended';
    END IF;
    IF (SELECT array_agg(r.activity_id ORDER BY r.slot) FROM recommend_activities(v_child) r)
       IS DISTINCT FROM v_ids THEN
        RAISE EXCEPTION 'asking again today changed the activities';
    END IF;

    -- 10. Another parent can't touch this child.
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
    BEGIN
        PERFORM * FROM start_assessment(v_child);
        RAISE EXCEPTION 'another parent started a check-in for this child';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'another parent%' THEN RAISE; END IF;
    END;
    BEGIN
        PERFORM * FROM recommend_activities(v_child);
        RAISE EXCEPTION 'another parent got this child''s activities';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'another parent%' THEN RAISE; END IF;
    END;

    RAISE NOTICE 'onboarding_flow: all checks passed';
END $$;

ROLLBACK;
