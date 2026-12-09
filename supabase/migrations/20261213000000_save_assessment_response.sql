-- FT-025: save an answer as it is tapped.
--
-- save_assessment_response(assessment_id, question_id, score) writes one
-- row per question: changing an answer updates that row instead of adding
-- another. It only accepts a question from the bank version and age band
-- the check-in was started with, and only while the check-in is in
-- progress. Answering a step with anything but its fallback trigger score
-- removes any deeper simpler steps saved for that slot, so the stored
-- answers match what the parent sees.

CREATE OR REPLACE FUNCTION save_assessment_response(
    p_assessment_id uuid,
    p_question_id   uuid,
    p_score         smallint
)
RETURNS timestamptz
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid      uuid := auth.uid();
    v_a        assessments%ROWTYPE;
    v_q        questions%ROWTYPE;
    v_trigger  smallint;
    v_saved_at timestamptz;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF p_score IS NULL OR p_score NOT IN (0, 1, 2) THEN
        RAISE EXCEPTION 'score must be 0, 1 or 2' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_a FROM assessments WHERE id = p_assessment_id FOR UPDATE;
    IF NOT FOUND OR NOT is_active_child_caregiver(v_a.child_id) THEN
        RAISE EXCEPTION 'assessment not found' USING ERRCODE = 'P0002';
    END IF;
    IF v_a.status <> 'in_progress' OR v_a.submitted_at IS NOT NULL THEN
        RAISE EXCEPTION 'assessment is no longer in progress' USING ERRCODE = '55000';
    END IF;

    SELECT * INTO v_q FROM questions
    WHERE id = p_question_id
      AND bank_version_id = v_a.question_bank_version_id
      AND is_active
      AND v_a.child_age_months BETWEEN age_min_months AND age_max_months;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'question is not part of this check-in' USING ERRCODE = '22023';
    END IF;

    INSERT INTO assessment_responses
        (assessment_id, question_id, slot_key, score, answered_by_user_id, answered_at)
    VALUES (p_assessment_id, p_question_id, v_q.slot_key, p_score, v_uid, now())
    ON CONFLICT (assessment_id, question_id) DO UPDATE
        SET score = EXCLUDED.score,
            answered_by_user_id = EXCLUDED.answered_by_user_id,
            answered_at = EXCLUDED.answered_at
    RETURNING answered_at INTO v_saved_at;

    SELECT trigger_score INTO v_trigger
    FROM question_fallbacks
    WHERE question_id = p_question_id
    ORDER BY priority
    LIMIT 1;

    IF v_trigger IS NULL OR v_trigger <> p_score THEN
        DELETE FROM assessment_responses r
        USING questions q
        WHERE r.assessment_id = p_assessment_id
          AND q.id = r.question_id
          AND q.slot_key = v_q.slot_key
          AND q.fallback_level > v_q.fallback_level;
    END IF;

    RETURN v_saved_at;
END;
$$;

REVOKE ALL ON FUNCTION save_assessment_response(uuid, uuid, smallint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION save_assessment_response(uuid, uuid, smallint) TO authenticated;
