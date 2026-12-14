-- FT-054: delete a child and everything recorded about them.
--
-- Only the child's active owner can do it. Retention (Security and Access
-- 7.1): the child profile, check-ins, answers, results, focus areas,
-- activity plans, sessions, feedback and AI run records are deleted. Consent
-- records stay as proof of consent but lose the child link. Audit logs stay;
-- a new 'child.deleted' entry records counts only, never names or answers.
--
-- Submitted answers and results are normally frozen by triggers. Both now
-- step aside for a DELETE only while delete_child is erasing that same
-- child: delete_child sets upprism.erasing_child for its own transaction.

CREATE OR REPLACE FUNCTION prevent_submitted_response_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
    v_id uuid := COALESCE(NEW.assessment_id, OLD.assessment_id);
BEGIN
    IF TG_OP = 'DELETE' AND EXISTS (
        SELECT 1 FROM assessments a
        WHERE a.id = v_id
          AND a.child_id::text = current_setting('upprism.erasing_child', true)
    ) THEN
        RETURN OLD;
    END IF;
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

CREATE OR REPLACE FUNCTION prevent_domain_result_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
    IF TG_OP = 'DELETE' AND EXISTS (
        SELECT 1 FROM assessments a
        WHERE a.id = OLD.assessment_id
          AND a.child_id::text = current_setting('upprism.erasing_child', true)
    ) THEN
        RETURN OLD;
    END IF;
    RAISE EXCEPTION 'domain results are fixed once calculated' USING ERRCODE = '55000';
END;
$$;

CREATE OR REPLACE FUNCTION delete_child(p_child_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_counts jsonb;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM child_caregivers cc
        WHERE cc.child_id = p_child_id AND cc.user_id = v_uid
          AND cc.is_active AND cc.role = 'owner'
    ) THEN
        -- Same answer for "not yours" and "doesn't exist".
        RAISE EXCEPTION 'only the child''s owner can delete this profile'
            USING ERRCODE = '42501';
    END IF;

    PERFORM 1 FROM children WHERE id = p_child_id FOR UPDATE;

    SELECT jsonb_build_object(
        'assessments', (SELECT count(*) FROM assessments WHERE child_id = p_child_id),
        'activity_sessions', (SELECT count(*) FROM activity_sessions WHERE child_id = p_child_id),
        'recommendations', (SELECT count(*) FROM activity_recommendations WHERE child_id = p_child_id),
        'ai_runs', (SELECT count(*) FROM ai_analysis_runs WHERE child_id = p_child_id),
        'caregivers', (SELECT count(*) FROM child_caregivers WHERE child_id = p_child_id)
    ) INTO v_counts;

    PERFORM set_config('upprism.erasing_child', p_child_id::text, true);

    DELETE FROM activity_sessions WHERE child_id = p_child_id;  -- feedback cascades
    DELETE FROM activity_recommendations WHERE child_id = p_child_id;
    DELETE FROM ai_analysis_runs WHERE child_id = p_child_id;
    DELETE FROM domain_results
    WHERE assessment_id IN (SELECT id FROM assessments WHERE child_id = p_child_id);
    DELETE FROM assessment_responses
    WHERE assessment_id IN (SELECT id FROM assessments WHERE child_id = p_child_id);
    DELETE FROM child_priorities WHERE child_id = p_child_id;
    DELETE FROM assessments WHERE child_id = p_child_id;
    UPDATE user_consents SET child_id = NULL WHERE child_id = p_child_id;
    DELETE FROM child_caregivers WHERE child_id = p_child_id;
    DELETE FROM children WHERE id = p_child_id;

    PERFORM set_config('upprism.erasing_child', '', true);

    INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
    VALUES (v_uid, 'child.deleted', 'child', p_child_id, v_counts);
END;
$$;

REVOKE ALL ON FUNCTION delete_child(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION delete_child(uuid) TO authenticated;
