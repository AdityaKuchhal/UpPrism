-- FT-023: Start a check-in, or resume the one in progress.
--
-- 1. Scoring v1: the rules the app scores with today (questionnaire_provider
--    .dart), stored so each assessment records which rules it used. The
--    numbers are product defaults pending clinical validation; a new
--    scoring version replaces them, never an edit to this one.
-- 2. At most one in-progress assessment per child (partial unique index).
-- 3. start_assessment(child_id): returns the child's in-progress draft if
--    it was started on today's active question bank and scoring versions;
--    otherwise creates one bound to them. A draft on an older version is
--    marked abandoned (kept for audit, Security & Access Q-04) and a new
--    one starts. Submitted and scored assessments are never returned or
--    reopened.

-- ── Scoring v1 ───────────────────────────────────────────────────────────
INSERT INTO scoring_versions (version, description, rules_json, status)
VALUES (
    'v1',
    'Launch scoring: 0-2 per slot, domain percentage, three bands',
    '{
        "answer_scores": {"not_yet": 0, "sometimes": 1, "consistently": 2},
        "slot_max": 2,
        "communication_slot": "round(average of answered steps in the slot)",
        "domain_percentage": "sum(slot scores) / (slots * slot_max) * 100",
        "bands": [
            {"code": "on_track", "min_percentage": 70},
            {"code": "developing", "min_percentage": 40},
            {"code": "needs_support", "min_percentage": 0}
        ]
    }'::jsonb,
    'active'
);

CREATE OR REPLACE FUNCTION active_scoring_version_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT id FROM scoring_versions
    WHERE status = 'active'
    ORDER BY created_at DESC
    LIMIT 1;
$$;

REVOKE ALL ON FUNCTION active_scoring_version_id() FROM PUBLIC;

-- ── One draft per child ──────────────────────────────────────────────────
CREATE UNIQUE INDEX assessments_one_in_progress_per_child
    ON assessments (child_id)
    WHERE status = 'in_progress';

-- ── Start or resume ──────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION start_assessment(p_child_id uuid)
RETURNS TABLE (
    assessment_id            uuid,
    status                   text,
    question_bank_version_id uuid,
    scoring_version_id       uuid,
    child_age_months         smallint,
    started_at               timestamptz,
    resumed                  boolean,
    restarted                boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
    v_uid       uuid := auth.uid();
    v_bank      uuid;
    v_scoring   uuid;
    v_draft     assessments%ROWTYPE;
    v_restarted boolean := false;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;

    -- Owners and editors only. Locks the child row so two taps on Start
    -- (or two devices) can't both create a draft.
    PERFORM 1
    FROM children c
    JOIN child_caregivers cc ON cc.child_id = c.id
    WHERE c.id = p_child_id
      AND c.is_active
      AND cc.user_id = v_uid
      AND cc.is_active
      AND cc.role IN ('owner', 'editor')
    FOR UPDATE OF c;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'child not found' USING ERRCODE = 'P0002';
    END IF;

    v_bank := active_question_bank_version_id();
    v_scoring := active_scoring_version_id();
    IF v_bank IS NULL OR v_scoring IS NULL THEN
        RAISE EXCEPTION 'no active question bank or scoring version'
            USING ERRCODE = 'P0002';
    END IF;

    SELECT * INTO v_draft
    FROM assessments a
    WHERE a.child_id = p_child_id AND a.status = 'in_progress';

    IF FOUND THEN
        IF v_draft.question_bank_version_id = v_bank
           AND v_draft.scoring_version_id = v_scoring THEN
            RETURN QUERY SELECT v_draft.id, v_draft.status,
                v_draft.question_bank_version_id, v_draft.scoring_version_id,
                v_draft.child_age_months, v_draft.started_at, true, false;
            RETURN;
        END IF;
        -- Started on content that has since changed: never mix versions in
        -- one check-in. Keep the old draft for audit, start again.
        UPDATE assessments SET status = 'abandoned' WHERE id = v_draft.id;
        v_restarted := true;
    END IF;

    -- The FT-019 trigger checks the age and freezes child_age_months.
    INSERT INTO assessments (child_id, started_by_user_id,
                             question_bank_version_id, scoring_version_id,
                             status)
    VALUES (p_child_id, v_uid, v_bank, v_scoring, 'in_progress')
    RETURNING * INTO v_draft;

    RETURN QUERY SELECT v_draft.id, v_draft.status,
        v_draft.question_bank_version_id, v_draft.scoring_version_id,
        v_draft.child_age_months, v_draft.started_at, false, v_restarted;
END;
$$;

REVOKE ALL ON FUNCTION start_assessment(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION start_assessment(uuid) TO authenticated;
