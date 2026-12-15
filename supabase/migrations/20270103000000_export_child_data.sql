-- FT-077: the owner downloads what is stored for one child.
-- Owner only, one child only, every request audit logged. Other people's
-- user ids (caregivers who answered or ran a session) are left out.

CREATE OR REPLACE FUNCTION export_child_data(p_child_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_export jsonb;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM child_caregivers cc
        WHERE cc.child_id = p_child_id AND cc.user_id = v_uid
          AND cc.is_active AND cc.role = 'owner'
    ) THEN
        RAISE EXCEPTION 'only the child''s owner can download this data'
            USING ERRCODE = '42501';
    END IF;

    SELECT jsonb_build_object(
        'format', 'upprism.child_export.v1',
        'exported_at', now(),
        'child', (
            SELECT jsonb_build_object(
                'name', c.preferred_name,
                'date_of_birth', c.date_of_birth,
                'gender', c.gender,
                'premature_birth', c.premature_birth,
                'gestational_weeks', c.gestational_weeks,
                'created_at', c.created_at,
                'updated_at', c.updated_at)
            FROM children c WHERE c.id = p_child_id),
        'focus_areas', COALESCE((
            SELECT jsonb_agg(jsonb_build_object(
                'domain', p.domain_code, 'rank', p.rank, 'source', p.source,
                'active', p.is_active, 'chosen_at', p.created_at,
                'ended_at', p.ended_at) ORDER BY p.created_at, p.rank)
            FROM child_priorities p WHERE p.child_id = p_child_id), '[]'),
        'questionnaires', COALESCE((
            SELECT jsonb_agg(jsonb_build_object(
                'status', a.status,
                'started_at', a.started_at,
                'submitted_at', a.submitted_at,
                'child_age_months', a.child_age_months,
                'answers', COALESCE((
                    SELECT jsonb_agg(jsonb_build_object(
                        'domain', q.domain_code,
                        'question', q.prompt,
                        'score', r.score,
                        'answered_at', r.answered_at) ORDER BY r.answered_at)
                    FROM assessment_responses r
                    JOIN questions q ON q.id = r.question_id
                    WHERE r.assessment_id = a.id), '[]'),
                'results', COALESCE((
                    SELECT jsonb_agg(jsonb_build_object(
                        'domain', d.domain_code,
                        'stage', d.display_level,
                        'percentage', d.percentage,
                        'explanation', d.explanation) ORDER BY d.domain_code)
                    FROM domain_results d WHERE d.assessment_id = a.id), '[]'))
                ORDER BY a.started_at)
            FROM assessments a WHERE a.child_id = p_child_id), '[]'),
        'activities', COALESCE((
            SELECT jsonb_agg(jsonb_build_object(
                'activity', act.title,
                'domain', act.domain_code,
                'status', s.status,
                'started_at', s.started_at,
                'completed_at', s.completed_at,
                'difficulty', f.difficulty,
                'engagement', f.engagement,
                'note', f.caregiver_note) ORDER BY s.started_at)
            FROM activity_sessions s
            JOIN activities act ON act.id = s.activity_id
            LEFT JOIN activity_feedback f ON f.activity_session_id = s.id
            WHERE s.child_id = p_child_id), '[]')
    ) INTO v_export;

    INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
    VALUES (v_uid, 'child.exported', 'child', p_child_id, jsonb_build_object(
        'questionnaires', jsonb_array_length(v_export->'questionnaires'),
        'activities', jsonb_array_length(v_export->'activities')));

    RETURN v_export;
END;
$$;

REVOKE ALL ON FUNCTION export_child_data(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION export_child_data(uuid) TO authenticated;
