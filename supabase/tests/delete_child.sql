-- FT-054: delete_child on a fresh child, as the newest parent who gave
-- child-data consent, rolled back. Run after the migration. Raises on the
-- first failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner uuid;
    v_child uuid := gen_random_uuid();
    v_keep  uuid := gen_random_uuid();
    v_qb    uuid;
    v_sv    uuid;
    v_q     uuid;
    v_act   uuid;
    v_a1    uuid := gen_random_uuid();
    v_a2    uuid := gen_random_uuid();
    v_rec   uuid := gen_random_uuid();
    v_sess  uuid := gen_random_uuid();
    v_cons  uuid := gen_random_uuid();
    v_meta  jsonb;
    v_n     int;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
    PERFORM create_child_profile(v_child, 'Deletetest',
        (current_date - interval '3 years')::date, 'girl', 'mother');
    PERFORM create_child_profile(v_keep, 'Keeptest',
        (current_date - interval '3 years')::date, 'boy', 'mother');
    SELECT id INTO v_qb FROM question_bank_versions ORDER BY created_at DESC LIMIT 1;
    SELECT id INTO v_sv FROM scoring_versions ORDER BY created_at DESC LIMIT 1;
    SELECT id INTO v_q FROM questions WHERE bank_version_id = v_qb LIMIT 1;
    SELECT id INTO v_act FROM activities LIMIT 1;

    -- A scored check-in with an answer and results, for both children.
    INSERT INTO assessments (id, child_id, started_by_user_id, question_bank_version_id,
                             scoring_version_id, status, started_at)
    VALUES (v_a1, v_child, v_owner, v_qb, v_sv, 'in_progress', now()),
           (v_a2, v_keep, v_owner, v_qb, v_sv, 'in_progress', now());
    INSERT INTO assessment_responses (assessment_id, question_id, slot_key, score, answered_by_user_id)
    VALUES (v_a1, v_q, 'test', 1, v_owner), (v_a2, v_q, 'test', 1, v_owner);
    UPDATE assessments SET status = 'scored', submitted_at = now(), completed_at = now()
    WHERE id IN (v_a1, v_a2);
    INSERT INTO domain_results (assessment_id, domain_code, raw_score, max_score,
                                percentage, display_level, explanation)
    VALUES (v_a1, 'fine_motor', 1, 2, 50, 'Building', 'x'),
           (v_a2, 'fine_motor', 1, 2, 50, 'Building', 'x');
    INSERT INTO child_priorities (child_id, domain_code, rank, source, is_active)
    VALUES (v_child, 'fine_motor', 1, 'system_suggested', true);
    INSERT INTO activity_recommendations (id, child_id, assessment_id, activity_id, domain_code,
                                          reason_code, source, status)
    VALUES (v_rec, v_child, v_a1, v_act, 'fine_motor', 'priority_domain', 'rules', 'active');
    INSERT INTO activity_sessions (id, child_id, activity_id, recommendation_id,
                                   performed_by_user_id, status)
    VALUES (v_sess, v_child, v_act, v_rec, v_owner, 'started');
    INSERT INTO user_consents (id, user_id, consent_type, document_version, child_id)
    VALUES (v_cons, v_owner, 'child_data', 'test', v_child);

    -- Someone else can't delete it, and gets the same answer as for a
    -- child that doesn't exist.
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
    BEGIN
        PERFORM delete_child(v_child);
        RAISE EXCEPTION 'FAIL: a stranger deleted the child';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
    BEGIN
        PERFORM delete_child(gen_random_uuid());
        RAISE EXCEPTION 'FAIL: deleting an unknown child did not refuse';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    -- An editor caregiver isn't the owner.
    UPDATE child_caregivers SET role = 'editor' WHERE child_id = v_child AND user_id = v_owner;
    BEGIN
        PERFORM delete_child(v_child);
        RAISE EXCEPTION 'FAIL: an editor deleted the child';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    UPDATE child_caregivers SET role = 'owner' WHERE child_id = v_child AND user_id = v_owner;

    PERFORM delete_child(v_child);

    SELECT (SELECT count(*) FROM children WHERE id = v_child)
         + (SELECT count(*) FROM child_caregivers WHERE child_id = v_child)
         + (SELECT count(*) FROM assessments WHERE child_id = v_child)
         + (SELECT count(*) FROM assessment_responses WHERE assessment_id = v_a1)
         + (SELECT count(*) FROM domain_results WHERE assessment_id = v_a1)
         + (SELECT count(*) FROM child_priorities WHERE child_id = v_child)
         + (SELECT count(*) FROM activity_recommendations WHERE child_id = v_child)
         + (SELECT count(*) FROM activity_sessions WHERE child_id = v_child)
      INTO v_n;
    IF v_n <> 0 THEN RAISE EXCEPTION 'FAIL: % rows left for the deleted child', v_n; END IF;

    IF NOT EXISTS (SELECT 1 FROM user_consents WHERE id = v_cons AND child_id IS NULL) THEN
        RAISE EXCEPTION 'FAIL: the consent record was not kept without the child';
    END IF;

    SELECT metadata INTO v_meta FROM audit_logs
    WHERE action = 'child.deleted' AND entity_id = v_child AND actor_user_id = v_owner;
    IF v_meta IS NULL OR (v_meta->>'assessments')::int <> 1 THEN
        RAISE EXCEPTION 'FAIL: audit entry missing or wrong: %', v_meta;
    END IF;
    IF v_meta::text ILIKE '%Deletetest%' THEN
        RAISE EXCEPTION 'FAIL: the audit entry holds the child''s name';
    END IF;

    -- The other child is untouched, and its results are still frozen.
    IF NOT EXISTS (SELECT 1 FROM domain_results WHERE assessment_id = v_a2) THEN
        RAISE EXCEPTION 'FAIL: the other child lost results';
    END IF;
    BEGIN
        DELETE FROM domain_results WHERE assessment_id = v_a2;
        RAISE EXCEPTION 'FAIL: results could be deleted outside delete_child';
    EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
    END;
    BEGIN
        DELETE FROM assessment_responses WHERE assessment_id = v_a2;
        RAISE EXCEPTION 'FAIL: answers could be deleted outside delete_child';
    EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
    END;
    IF current_setting('upprism.erasing_child', true) <> '' THEN
        RAISE EXCEPTION 'FAIL: the erase flag was left set';
    END IF;
END;
$$;

ROLLBACK;
