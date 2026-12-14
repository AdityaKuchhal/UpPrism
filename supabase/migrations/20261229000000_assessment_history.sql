-- FT-050: questionnaire history for one child.
--
-- Scored questionnaires, newest first, each with the results stored when
-- it was scored (never recalculated), the question bank and scoring
-- version it used, the focus areas in force until the next one, and its
-- three strongest areas other than those. Unfinished ones (in progress, or submitted and not yet
-- scored) come back apart, with how many questions were answered.
--
-- Active caregivers of the child only. Read only.

CREATE OR REPLACE FUNCTION assessment_history(p_child_id uuid)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_scored     jsonb;
    v_unfinished jsonb;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF NOT is_active_child_caregiver(p_child_id) THEN
        RAISE EXCEPTION 'child not found' USING ERRCODE = 'P0002';
    END IF;

    WITH s AS (
        SELECT a.id, a.submitted_at, a.completed_at,
               qb.version AS question_bank_version,
               sv.version AS scoring_version,
               row_number() OVER (ORDER BY a.completed_at, a.id) AS number,
               coalesce(lead(a.completed_at) OVER (ORDER BY a.completed_at, a.id),
                        now()) AS until
        FROM assessments a
        JOIN question_bank_versions qb ON qb.id = a.question_bank_version_id
        JOIN scoring_versions sv ON sv.id = a.scoring_version_id
        WHERE a.child_id = p_child_id AND a.status = 'scored'
    )
    SELECT coalesce(jsonb_agg(jsonb_build_object(
               'assessment_id', s.id,
               'number', s.number,
               'submitted_at', s.submitted_at,
               'completed_at', s.completed_at,
               'question_bank_version', s.question_bank_version,
               'scoring_version', s.scoring_version,
               'domains', (
                   SELECT coalesce(jsonb_agg(jsonb_build_object(
                              'domain_code', dr.domain_code,
                              'raw_score', dr.raw_score,
                              'max_score', dr.max_score,
                              'percentage', dr.percentage,
                              'display_level', dr.display_level,
                              'explanation', dr.explanation
                          ) ORDER BY dr.percentage, dr.domain_code), '[]'::jsonb)
                   FROM domain_results dr WHERE dr.assessment_id = s.id),
               'strongest', (
                   SELECT coalesce(jsonb_agg(x.domain_code ORDER BY x.percentage DESC, x.domain_code), '[]'::jsonb)
                   FROM (SELECT dr.domain_code, dr.percentage FROM domain_results dr
                         WHERE dr.assessment_id = s.id
                           AND NOT f.codes ? dr.domain_code
                         ORDER BY dr.percentage DESC, dr.domain_code LIMIT 3) x),
               'focus', f.codes
           ) ORDER BY s.completed_at DESC, s.id DESC), '[]'::jsonb)
    INTO v_scored
    FROM s
    CROSS JOIN LATERAL (
        SELECT coalesce(jsonb_agg(cp.domain_code ORDER BY cp.rank), '[]'::jsonb) AS codes
        FROM child_priorities cp
        WHERE cp.child_id = p_child_id
          AND cp.created_at >= s.completed_at
          AND cp.created_at <= s.until
          AND (cp.ended_at IS NULL OR cp.ended_at > s.until)
    ) f;

    SELECT coalesce(jsonb_agg(jsonb_build_object(
               'assessment_id', a.id,
               'status', a.status,
               'started_at', a.started_at,
               'answered', (SELECT count(*) FROM assessment_responses r
                            WHERE r.assessment_id = a.id)
           ) ORDER BY a.started_at DESC), '[]'::jsonb)
    INTO v_unfinished
    FROM assessments a
    WHERE a.child_id = p_child_id AND a.status IN ('in_progress', 'submitted');

    RETURN jsonb_build_object('scored', v_scored, 'unfinished', v_unfinished);
END; $$;

REVOKE ALL ON FUNCTION assessment_history(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION assessment_history(uuid) TO authenticated;
