-- FT-029: submit and finalize a check-in.
--
-- submit_assessment(assessment_id, question_bank_version_id,
-- scoring_version_id, answers) marks the check-in submitted once the
-- server agrees it is complete:
--   * the caller is an active caregiver of the child;
--   * the check-in is in progress (a submitted or scored one returns as it
--     is, so a second tap or a second device never finalizes twice);
--   * the versions the app answered on are the ones the check-in is bound
--     to;
--   * the answers the app sends are exactly the answers saved here, so a
--     device that is behind, or an edited payload, is refused;
--   * every saved answer is for an eligible question of this check-in;
--   * every slot is answered down its fallback chain: a step answered with
--     its trigger score needs the next step answered, and no step past
--     where the chain stops has an answer.
-- Responses are then frozen: save_assessment_response already refuses a
-- check-in that isn't in progress, and a trigger refuses any other write.
-- The audit row records the submission without any answers.

CREATE OR REPLACE FUNCTION submit_assessment(
    p_assessment_id            uuid,
    p_question_bank_version_id uuid,
    p_scoring_version_id       uuid,
    p_answers                  jsonb
)
RETURNS TABLE (
    assessment_id     uuid,
    status            text,
    submitted_at      timestamptz,
    already_submitted boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
    v_uid     uuid := auth.uid();
    v_a       assessments%ROWTYPE;
    v_slot    record;
    v_qid     uuid;
    v_score   smallint;
    v_next    uuid;
    v_trigger smallint;
    v_reached uuid[] := '{}';
    v_count   integer;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF p_answers IS NULL OR jsonb_typeof(p_answers) <> 'object' THEN
        RAISE EXCEPTION 'answers must be an object' USING ERRCODE = '22023';
    END IF;
    IF (SELECT count(*) FROM jsonb_object_keys(p_answers)) > 200 THEN
        RAISE EXCEPTION 'too many answers' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_a FROM assessments a WHERE a.id = p_assessment_id FOR UPDATE;
    IF NOT FOUND OR NOT is_active_child_caregiver(v_a.child_id) THEN
        RAISE EXCEPTION 'assessment not found' USING ERRCODE = 'P0002';
    END IF;

    -- Already done: answer the same way again, change nothing.
    IF v_a.status IN ('submitted', 'scored') THEN
        RETURN QUERY SELECT v_a.id, v_a.status, v_a.submitted_at, true;
        RETURN;
    END IF;
    IF v_a.status <> 'in_progress' THEN
        RAISE EXCEPTION 'assessment is no longer in progress' USING ERRCODE = '55000';
    END IF;

    IF p_question_bank_version_id IS DISTINCT FROM v_a.question_bank_version_id
       OR p_scoring_version_id IS DISTINCT FROM v_a.scoring_version_id THEN
        RAISE EXCEPTION 'check-in is on a different version' USING ERRCODE = '22023';
    END IF;

    -- The app's answers must be the saved answers, nothing more or less.
    IF EXISTS (
        SELECT 1 FROM jsonb_each(p_answers) e
        WHERE jsonb_typeof(e.value) <> 'number'
           OR e.key !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    ) THEN
        RAISE EXCEPTION 'answers are malformed' USING ERRCODE = '22023';
    END IF;
    IF EXISTS (
        (SELECT r.question_id, r.score::numeric
           FROM assessment_responses r WHERE r.assessment_id = v_a.id
         EXCEPT
         SELECT e.key::uuid, (e.value #>> '{}')::numeric FROM jsonb_each(p_answers) e)
        UNION ALL
        (SELECT e.key::uuid, (e.value #>> '{}')::numeric FROM jsonb_each(p_answers) e
         EXCEPT
         SELECT r.question_id, r.score::numeric
           FROM assessment_responses r WHERE r.assessment_id = v_a.id)
    ) THEN
        RAISE EXCEPTION 'answers do not match what was saved' USING ERRCODE = '22023';
    END IF;

    -- Walk each slot from its first question down the fallback chain.
    FOR v_slot IN
        SELECT q.id
        FROM questions q
        WHERE q.bank_version_id = v_a.question_bank_version_id
          AND q.is_active
          AND q.fallback_level = 0
          AND v_a.child_age_months BETWEEN q.age_min_months AND q.age_max_months
    LOOP
        v_qid := v_slot.id;
        LOOP
            SELECT r.score INTO v_score
            FROM assessment_responses r
            WHERE r.assessment_id = v_a.id AND r.question_id = v_qid;
            IF NOT FOUND THEN
                RAISE EXCEPTION 'not every question is answered' USING ERRCODE = '22023';
            END IF;
            v_reached := v_reached || v_qid;

            v_next := NULL;
            v_trigger := NULL;
            SELECT f.fallback_question_id, f.trigger_score INTO v_next, v_trigger
            FROM question_fallbacks f
            JOIN questions fq ON fq.id = f.fallback_question_id
            WHERE f.question_id = v_qid
              AND fq.is_active
              AND v_a.child_age_months BETWEEN fq.age_min_months AND fq.age_max_months
            ORDER BY f.priority
            LIMIT 1;
            EXIT WHEN v_next IS NULL OR v_score <> v_trigger;
            v_qid := v_next;
        END LOOP;
    END LOOP;

    IF cardinality(v_reached) = 0 THEN
        RAISE EXCEPTION 'check-in has no questions' USING ERRCODE = '22023';
    END IF;
    IF EXISTS (
        SELECT 1 FROM assessment_responses r
        WHERE r.assessment_id = v_a.id AND NOT (r.question_id = ANY (v_reached))
    ) THEN
        RAISE EXCEPTION 'an answer is for a step that was not reached' USING ERRCODE = '22023';
    END IF;

    UPDATE assessments a
    SET status = 'submitted', submitted_at = now()
    WHERE a.id = v_a.id
    RETURNING * INTO v_a;

    SELECT count(*) INTO v_count FROM assessment_responses r WHERE r.assessment_id = v_a.id;
    INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
    VALUES (v_uid, 'assessment.submitted', 'assessment', v_a.id,
            jsonb_build_object(
                'question_bank_version_id', v_a.question_bank_version_id,
                'scoring_version_id', v_a.scoring_version_id,
                'response_count', v_count));

    RETURN QUERY SELECT v_a.id, v_a.status, v_a.submitted_at, false;
END;
$$;

REVOKE ALL ON FUNCTION submit_assessment(uuid, uuid, uuid, jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION submit_assessment(uuid, uuid, uuid, jsonb) TO authenticated;

-- ── Frozen once submitted ────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION prevent_submitted_response_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
    v_id uuid := COALESCE(NEW.assessment_id, OLD.assessment_id);
BEGIN
    IF EXISTS (
        SELECT 1 FROM assessments a
        WHERE a.id = v_id AND (a.submitted_at IS NOT NULL OR a.status <> 'in_progress')
    ) THEN
        RAISE EXCEPTION 'answers are locked once the check-in is submitted'
            USING ERRCODE = '55000';
    END IF;
    RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE TRIGGER trg_assessment_responses_frozen
    BEFORE INSERT OR UPDATE OR DELETE ON assessment_responses
    FOR EACH ROW
    EXECUTE FUNCTION prevent_submitted_response_change();
