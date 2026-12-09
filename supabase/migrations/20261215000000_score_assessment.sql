-- FT-030: score a submitted check-in on the server.
--
-- score_assessment(assessment_id) turns the submitted answers into one
-- domain_results row per domain, using the scoring version the check-in
-- is bound to (rules_json), never a score sent by the app:
--   * slot score: round(average of the answered steps in the slot). A slot
--     with one question is that answer; a Communication slot that went to
--     simpler steps averages them (the configured communication_slot rule).
--   * domain: raw = sum of slot scores, max = slots * slot_max,
--     percentage = raw / max * 100 (2 decimals).
--   * band: the first rules_json.bands entry whose min_percentage the
--     domain reaches, shown to parents as Emerging / Building / Consistent
--     with a short plain sentence. No diagnostic wording.
-- The check-in then becomes 'scored'. Scoring again returns the stored
-- results, so the same answers and version always give the same results.
-- domain_results rows can't be changed or removed afterwards, so nothing
-- later (activities included) moves a score.

CREATE OR REPLACE FUNCTION score_assessment(p_assessment_id uuid)
RETURNS TABLE (
    domain_code   text,
    raw_score     numeric,
    max_score     numeric,
    percentage    numeric,
    display_level text,
    explanation   text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
    v_uid      uuid := auth.uid();
    v_a        assessments%ROWTYPE;
    v_rules    jsonb;
    v_slot_max numeric;
    v_slot     record;
    v_qid      uuid;
    v_score    smallint;
    v_next     uuid;
    v_trigger  smallint;
    v_sum      numeric;
    v_steps    integer;
    v_domains  text[] := '{}';
    v_scores   numeric[] := '{}';
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_a FROM assessments a WHERE a.id = p_assessment_id FOR UPDATE;
    IF NOT FOUND OR NOT is_active_child_caregiver(v_a.child_id) THEN
        RAISE EXCEPTION 'assessment not found' USING ERRCODE = 'P0002';
    END IF;

    IF v_a.status = 'submitted' THEN
        SELECT s.rules_json INTO v_rules FROM scoring_versions s WHERE s.id = v_a.scoring_version_id;
        v_slot_max := (v_rules ->> 'slot_max')::numeric;
        IF v_slot_max IS NULL OR v_slot_max <= 0
           OR jsonb_typeof(v_rules -> 'bands') <> 'array'
           OR coalesce(v_rules ->> 'communication_slot', '') NOT LIKE 'round(average of answered steps%' THEN
            RAISE EXCEPTION 'scoring version % is not supported', v_a.scoring_version_id
                USING ERRCODE = '22023';
        END IF;

        -- Same walk as submit_assessment: each slot from its first question
        -- down the fallback chain as far as the answers reached.
        FOR v_slot IN
            SELECT q.id, q.domain_code
            FROM questions q
            WHERE q.bank_version_id = v_a.question_bank_version_id
              AND q.is_active
              AND q.fallback_level = 0
              AND v_a.child_age_months BETWEEN q.age_min_months AND q.age_max_months
        LOOP
            v_qid := v_slot.id;
            v_sum := 0;
            v_steps := 0;
            LOOP
                SELECT r.score INTO v_score
                FROM assessment_responses r
                WHERE r.assessment_id = v_a.id AND r.question_id = v_qid;
                IF NOT FOUND THEN
                    RAISE EXCEPTION 'submitted check-in is missing an answer' USING ERRCODE = '22023';
                END IF;
                v_sum := v_sum + v_score;
                v_steps := v_steps + 1;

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
            v_domains := v_domains || v_slot.domain_code::text;
            v_scores := v_scores || round(v_sum / v_steps);
        END LOOP;

        INSERT INTO domain_results
            (assessment_id, domain_code, raw_score, max_score, percentage, display_level, explanation)
        SELECT v_a.id, d.domain_code, d.raw, d.mx, d.pct,
               CASE b.code
                   WHEN 'on_track'   THEN 'Consistent'
                   WHEN 'developing' THEN 'Building'
                   ELSE 'Emerging'
               END,
               CASE b.code
                   WHEN 'on_track'   THEN 'Most of these skills show up on most days.'
                   WHEN 'developing' THEN 'Some of these skills are showing up, with more on the way.'
                   ELSE 'These skills are just starting to show up.'
               END
        FROM (
            SELECT s.domain_code,
                   sum(s.score) AS raw,
                   count(*) * v_slot_max AS mx,
                   round(sum(s.score) / (count(*) * v_slot_max) * 100, 2) AS pct
            FROM unnest(v_domains, v_scores) AS s(domain_code, score)
            GROUP BY s.domain_code
        ) d
        CROSS JOIN LATERAL (
            SELECT bd ->> 'code' AS code
            FROM jsonb_array_elements(v_rules -> 'bands') bd
            WHERE d.pct >= (bd ->> 'min_percentage')::numeric
            ORDER BY (bd ->> 'min_percentage')::numeric DESC
            LIMIT 1
        ) b;

        IF (SELECT count(*) FROM domain_results dr WHERE dr.assessment_id = v_a.id) <> 8 THEN
            RAISE EXCEPTION 'check-in did not cover all eight domains' USING ERRCODE = '22023';
        END IF;

        UPDATE assessments a
        SET status = 'scored', completed_at = now()
        WHERE a.id = v_a.id;

        INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
        VALUES (v_uid, 'assessment.scored', 'assessment', v_a.id,
                jsonb_build_object('scoring_version_id', v_a.scoring_version_id));
    ELSIF v_a.status <> 'scored' THEN
        RAISE EXCEPTION 'assessment is not submitted' USING ERRCODE = '55000';
    END IF;

    RETURN QUERY
    SELECT dr.domain_code, dr.raw_score, dr.max_score, dr.percentage,
           dr.display_level, dr.explanation
    FROM domain_results dr
    WHERE dr.assessment_id = v_a.id
    ORDER BY dr.percentage, dr.domain_code;
END;
$$;

REVOKE ALL ON FUNCTION score_assessment(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION score_assessment(uuid) TO authenticated;

-- ── Results never change ─────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION prevent_domain_result_change()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION 'domain results are fixed once calculated' USING ERRCODE = '55000';
END;
$$;

DROP TRIGGER IF EXISTS trg_domain_results_fixed ON domain_results;
CREATE TRIGGER trg_domain_results_fixed
    BEFORE UPDATE OR DELETE ON domain_results
    FOR EACH ROW
    EXECUTE FUNCTION prevent_domain_result_change();

-- ── Finish a check-in that was submitted but not scored ─────────────────
-- start_assessment (FT-023) only resumed in-progress check-ins, so one left
-- submitted (the app stopped between submit and score) could never be
-- reached again. It now comes back first; the app shows it complete and
-- See results submits (already done) and scores it.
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

    -- Submitted but not scored yet (the app stopped between the two
    -- calls): hand it back so the app can finish scoring it. It keeps the
    -- versions it was submitted on.
    SELECT * INTO v_draft
    FROM assessments a
    WHERE a.child_id = p_child_id AND a.status = 'submitted'
    ORDER BY a.submitted_at DESC
    LIMIT 1;
    IF FOUND THEN
        RETURN QUERY SELECT v_draft.id, v_draft.status,
            v_draft.question_bank_version_id, v_draft.scoring_version_id,
            v_draft.child_age_months, v_draft.started_at, true, false;
        RETURN;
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
