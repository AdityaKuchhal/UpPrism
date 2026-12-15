-- FT-077: export_child_data as the newest parent who gave child-data
-- consent, rolled back. Run after the migration. Raises on the first
-- failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner uuid;
    v_child uuid := gen_random_uuid();
    v_other uuid := gen_random_uuid();
    v_qb    uuid;
    v_sv    uuid;
    v_q     uuid;
    v_act   uuid;
    v_a1    uuid := gen_random_uuid();
    v_a2    uuid := gen_random_uuid();
    v_sess  uuid := gen_random_uuid();
    v_out   jsonb;
    v_n     int;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
    PERFORM create_child_profile(v_child, 'Exporttest',
        (current_date - interval '3 years')::date, 'girl', 'mother');
    PERFORM create_child_profile(v_other, 'Othertest',
        (current_date - interval '3 years')::date, 'boy', 'mother');
    SELECT id INTO v_qb FROM question_bank_versions ORDER BY created_at DESC LIMIT 1;
    SELECT id INTO v_sv FROM scoring_versions ORDER BY created_at DESC LIMIT 1;
    SELECT id INTO v_q FROM questions WHERE bank_version_id = v_qb LIMIT 1;
    SELECT id INTO v_act FROM activities LIMIT 1;

    INSERT INTO assessments (id, child_id, started_by_user_id, question_bank_version_id,
                             scoring_version_id, status, started_at)
    VALUES (v_a1, v_child, v_owner, v_qb, v_sv, 'in_progress', now()),
           (v_a2, v_other, v_owner, v_qb, v_sv, 'in_progress', now());
    INSERT INTO assessment_responses (assessment_id, question_id, slot_key, score, answered_by_user_id)
    VALUES (v_a1, v_q, 'test', 1, v_owner), (v_a2, v_q, 'test', 2, v_owner);
    UPDATE assessments SET status = 'scored', submitted_at = now(), completed_at = now()
    WHERE id IN (v_a1, v_a2);
    INSERT INTO domain_results (assessment_id, domain_code, raw_score, max_score,
                                percentage, display_level, explanation)
    VALUES (v_a1, 'fine_motor', 1, 2, 50, 'Building', 'mine'),
           (v_a2, 'fine_motor', 1, 2, 50, 'Building', 'other');
    INSERT INTO activity_sessions (id, child_id, activity_id, performed_by_user_id, status)
    VALUES (v_sess, v_child, v_act, v_owner, 'started');

    -- A stranger, an unknown child and a non-owner caregiver are refused.
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
    BEGIN
        PERFORM export_child_data(v_child);
        RAISE EXCEPTION 'FAIL: a stranger exported the child';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
    BEGIN
        PERFORM export_child_data(gen_random_uuid());
        RAISE EXCEPTION 'FAIL: exporting an unknown child did not refuse';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    UPDATE child_caregivers SET role = 'editor' WHERE child_id = v_child AND user_id = v_owner;
    BEGIN
        PERFORM export_child_data(v_child);
        RAISE EXCEPTION 'FAIL: an editor exported the child';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    UPDATE child_caregivers SET role = 'owner' WHERE child_id = v_child AND user_id = v_owner;

    -- The owner gets this child's data and nothing of the other child.
    v_out := export_child_data(v_child);
    IF v_out->'child'->>'name' <> 'Exporttest' THEN
        RAISE EXCEPTION 'FAIL: wrong child: %', v_out->'child';
    END IF;
    IF jsonb_array_length(v_out->'questionnaires') <> 1 THEN
        RAISE EXCEPTION 'FAIL: expected 1 questionnaire, got %', v_out->'questionnaires';
    END IF;
    IF v_out->'questionnaires'->0->'answers'->0->>'score' <> '1'
       OR v_out->'questionnaires'->0->'results'->0->>'explanation' <> 'mine' THEN
        RAISE EXCEPTION 'FAIL: answers or results wrong: %', v_out->'questionnaires';
    END IF;
    IF jsonb_array_length(v_out->'activities') <> 1 THEN
        RAISE EXCEPTION 'FAIL: expected 1 activity, got %', v_out->'activities';
    END IF;
    IF v_out::text LIKE '%Othertest%' OR v_out::text LIKE '%"other"%'
       OR v_out::text LIKE '%' || v_owner::text || '%' THEN
        RAISE EXCEPTION 'FAIL: the export holds another child or a user id';
    END IF;

    -- Logged once, for this child.
    SELECT count(*) INTO v_n FROM audit_logs
    WHERE action = 'child.exported' AND entity_id = v_child AND actor_user_id = v_owner;
    IF v_n <> 1 THEN
        RAISE EXCEPTION 'FAIL: expected 1 audit entry, got %', v_n;
    END IF;
END;
$$;

ROLLBACK;
