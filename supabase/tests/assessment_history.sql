-- FT-050: assessment_history on a fresh child, as the newest parent who
-- gave child-data consent, rolled back. Run after the migration. Raises on
-- the first failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner uuid;
    v_child uuid := gen_random_uuid();
    v_other uuid := gen_random_uuid();
    v_qb    uuid;
    v_sv    uuid;
    v_a1    uuid := gen_random_uuid();
    v_a2    uuid := gen_random_uuid();
    v_a3    uuid := gen_random_uuid();
    v_codes text[] := ARRAY['fine_motor','gross_motor','daily_living','sensory',
                            'attention_play','cognitive','social_emotional','communication'];
    v_h     jsonb;
    v_got   text;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
    PERFORM create_child_profile(v_child, 'Historytest',
        (current_date - interval '3 years')::date, 'girl', 'mother');
    SELECT id INTO v_qb FROM question_bank_versions ORDER BY created_at DESC LIMIT 1;
    SELECT id INTO v_sv FROM scoring_versions ORDER BY created_at DESC LIMIT 1;

    -- Two scored check-ins 50 days apart, and one still in progress.
    INSERT INTO assessments (id, child_id, started_by_user_id, question_bank_version_id,
                             scoring_version_id, status, started_at, submitted_at, completed_at)
    VALUES (v_a1, v_child, v_owner, v_qb, v_sv, 'scored',
            now() - interval '60 days', now() - interval '60 days', now() - interval '60 days'),
           (v_a2, v_child, v_owner, v_qb, v_sv, 'scored',
            now() - interval '10 days', now() - interval '10 days', now() - interval '10 days'),
           (v_a3, v_child, v_owner, v_qb, v_sv, 'in_progress', now(), NULL, NULL);

    -- Stored results. Fine motor's level on the first one doesn't match its
    -- percentage on purpose: history must return what was stored.
    INSERT INTO domain_results (assessment_id, domain_code, raw_score, max_score,
                                percentage, display_level, explanation)
    SELECT v_a1, c, i, 10, i * 10,
           CASE WHEN c = 'fine_motor' THEN 'Consistent' ELSE 'Building' END, 'stored ' || c
    FROM unnest(v_codes) WITH ORDINALITY AS t(c, i);
    INSERT INTO domain_results (assessment_id, domain_code, raw_score, max_score,
                                percentage, display_level, explanation)
    SELECT v_a2, c, 9 - i, 10, (9 - i) * 10, 'Building', 'stored ' || c
    FROM unnest(v_codes) WITH ORDINALITY AS t(c, i);

    -- Focus areas: one set after the first check-in, replaced after the second.
    INSERT INTO child_priorities (child_id, domain_code, rank, source, is_active, created_at, ended_at)
    VALUES (v_child, 'fine_motor', 1, 'system_suggested', false,
            now() - interval '60 days' + interval '1 minute', now() - interval '10 days' + interval '1 minute'),
           (v_child, 'gross_motor', 2, 'system_suggested', false,
            now() - interval '60 days' + interval '1 minute', now() - interval '10 days' + interval '1 minute'),
           (v_child, 'daily_living', 3, 'caregiver_selected', false,
            now() - interval '60 days' + interval '1 minute', now() - interval '10 days' + interval '1 minute'),
           (v_child, 'communication', 1, 'system_suggested', true,
            now() - interval '10 days' + interval '1 minute', NULL),
           (v_child, 'gross_motor', 2, 'system_suggested', true,
            now() - interval '10 days' + interval '1 minute', NULL),
           (v_child, 'cognitive', 3, 'system_suggested', true,
            now() - interval '10 days' + interval '1 minute', NULL);

    v_h := assessment_history(v_child);

    -- 1. Scored only, newest first, numbered from the first.
    IF jsonb_array_length(v_h->'scored') <> 2
       OR (v_h->'scored'->0->>'assessment_id')::uuid <> v_a2
       OR (v_h->'scored'->0->>'number')::int <> 2
       OR (v_h->'scored'->1->>'number')::int <> 1 THEN
        RAISE EXCEPTION 'scored list: %', v_h->'scored';
    END IF;

    -- 2. Stored results come back as stored, lowest first.
    SELECT d->>'display_level' INTO v_got
    FROM jsonb_array_elements(v_h->'scored'->1->'domains') d WHERE d->>'domain_code' = 'fine_motor';
    IF v_got <> 'Consistent' OR jsonb_array_length(v_h->'scored'->1->'domains') <> 8
       OR v_h->'scored'->1->'domains'->0->>'domain_code' <> 'fine_motor' THEN
        RAISE EXCEPTION 'stored results: %', v_h->'scored'->1->'domains';
    END IF;
    IF v_h->'scored'->0->>'question_bank_version' IS NULL
       OR v_h->'scored'->0->>'scoring_version' IS NULL THEN
        RAISE EXCEPTION 'versions missing';
    END IF;

    -- 3. Focus areas of each check-in's own time; strongest three leave
    --    those out (on the second, gross motor is a focus area).
    IF v_h->'scored'->1->'strongest' <> '["communication","social_emotional","cognitive"]'::jsonb
       OR v_h->'scored'->0->'strongest' <> '["fine_motor","daily_living","sensory"]'::jsonb THEN
        RAISE EXCEPTION 'strongest: % / %', v_h->'scored'->1->'strongest', v_h->'scored'->0->'strongest';
    END IF;
    IF v_h->'scored'->1->'focus' <> '["fine_motor","gross_motor","daily_living"]'::jsonb
       OR v_h->'scored'->0->'focus' <> '["communication","gross_motor","cognitive"]'::jsonb THEN
        RAISE EXCEPTION 'focus: % / %', v_h->'scored'->1->'focus', v_h->'scored'->0->'focus';
    END IF;

    -- 4. The unfinished one is kept apart.
    IF jsonb_array_length(v_h->'unfinished') <> 1
       OR (v_h->'unfinished'->0->>'assessment_id')::uuid <> v_a3
       OR v_h->'unfinished'->0->>'status' <> 'in_progress'
       OR (v_h->'unfinished'->0->>'answered')::int <> 0 THEN
        RAISE EXCEPTION 'unfinished: %', v_h->'unfinished';
    END IF;

    -- 5. Someone else's child is refused.
    BEGIN
        PERFORM assessment_history(v_other);
        RAISE EXCEPTION 'other child allowed';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;
END $$;

ROLLBACK;
