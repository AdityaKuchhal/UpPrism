-- FT-055: delete_account for a throwaway parent made here, rolled back. Run
-- after the migration. Raises on the first failure; otherwise ends with
-- "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_uid   uuid := gen_random_uuid();
    v_child uuid := gen_random_uuid();
    v_qb    uuid;
    v_sv    uuid;
    v_q     uuid;
    v_a     uuid := gen_random_uuid();
    v_cons  uuid := gen_random_uuid();
    v_log   uuid := gen_random_uuid();
    v_now   bigint := extract(epoch FROM now())::bigint;
    v_n     int;
BEGIN
    INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data,
                            created_at, updated_at)
    VALUES (v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated',
            'authenticated', 'deletetest-' || v_uid || '@example.com',
            '{"full_name":"Delete Test"}', now(), now());
    INSERT INTO user_consents (id, user_id, consent_type, document_version)
    VALUES (v_cons, v_uid, 'child_data', 'test');

    -- Signed in 20 minutes ago: refused, nothing touched.
    PERFORM set_config('request.jwt.claims', jsonb_build_object(
        'sub', v_uid, 'role', 'authenticated',
        'amr', jsonb_build_array(jsonb_build_object('method', 'password',
               'timestamp', v_now - 1200)))::text, true);
    PERFORM create_child_profile(v_child, 'Accounttest',
        (current_date - interval '3 years')::date, 'girl', 'mother');
    BEGIN
        PERFORM delete_account();
        RAISE EXCEPTION 'FAIL: an old sign-in deleted the account';
    EXCEPTION WHEN SQLSTATE '28000' THEN NULL;
    END;
    IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = v_uid) THEN
        RAISE EXCEPTION 'FAIL: the refused attempt removed the user';
    END IF;

    -- A scored check-in, so frozen answers and results are erased too.
    SELECT id INTO v_qb FROM question_bank_versions ORDER BY created_at DESC LIMIT 1;
    SELECT id INTO v_sv FROM scoring_versions ORDER BY created_at DESC LIMIT 1;
    SELECT id INTO v_q FROM questions WHERE bank_version_id = v_qb LIMIT 1;
    INSERT INTO assessments (id, child_id, started_by_user_id, question_bank_version_id,
                             scoring_version_id, status, started_at)
    VALUES (v_a, v_child, v_uid, v_qb, v_sv, 'in_progress', now());
    INSERT INTO assessment_responses (assessment_id, question_id, slot_key, score, answered_by_user_id)
    VALUES (v_a, v_q, 'test', 1, v_uid);
    UPDATE assessments SET status = 'scored', submitted_at = now(), completed_at = now()
    WHERE id = v_a;
    INSERT INTO domain_results (assessment_id, domain_code, raw_score, max_score,
                                percentage, display_level, explanation)
    VALUES (v_a, 'fine_motor', 1, 2, 50, 'Building', 'x');
    INSERT INTO audit_logs (id, actor_user_id, action, entity_type, entity_id)
    VALUES (v_log, v_uid, 'test.event', 'user', v_uid);

    -- The child erase can't be called directly.
    IF has_function_privilege('authenticated', 'erase_child_data(uuid)', 'execute') THEN
        RAISE EXCEPTION 'FAIL: erase_child_data is callable by users';
    END IF;

    -- Fresh sign-in: deleted.
    PERFORM set_config('request.jwt.claims', jsonb_build_object(
        'sub', v_uid, 'role', 'authenticated',
        'amr', jsonb_build_array(jsonb_build_object('method', 'password',
               'timestamp', v_now - 30)))::text, true);
    PERFORM delete_account();

    SELECT (SELECT count(*) FROM auth.users WHERE id = v_uid)
         + (SELECT count(*) FROM profiles WHERE user_id = v_uid)
         + (SELECT count(*) FROM children WHERE id = v_child)
         + (SELECT count(*) FROM child_caregivers WHERE user_id = v_uid)
         + (SELECT count(*) FROM assessments WHERE id = v_a)
         + (SELECT count(*) FROM assessment_responses WHERE assessment_id = v_a)
         + (SELECT count(*) FROM domain_results WHERE assessment_id = v_a)
      INTO v_n;
    IF v_n <> 0 THEN RAISE EXCEPTION 'FAIL: % rows left for the account', v_n; END IF;

    IF NOT EXISTS (SELECT 1 FROM user_consents
                   WHERE id = v_cons AND user_id IS NULL AND child_id IS NULL) THEN
        RAISE EXCEPTION 'FAIL: the consent record was not kept without identifiers';
    END IF;
    IF EXISTS (SELECT 1 FROM audit_logs WHERE actor_user_id = v_uid OR entity_id = v_uid) THEN
        RAISE EXCEPTION 'FAIL: audit logs still name the parent';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM audit_logs WHERE id = v_log) THEN
        RAISE EXCEPTION 'FAIL: an audit entry was deleted instead of anonymised';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM audit_logs WHERE action = 'account.deleted'
                   AND actor_user_id IS NULL AND (metadata->>'children')::int = 1) THEN
        RAISE EXCEPTION 'FAIL: no account.deleted audit entry';
    END IF;

    -- Not signed in at all: refused.
    PERFORM set_config('request.jwt.claims', '{}', true);
    BEGIN
        PERFORM delete_account();
        RAISE EXCEPTION 'FAIL: delete_account ran without a user';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END;
$$;

ROLLBACK;
