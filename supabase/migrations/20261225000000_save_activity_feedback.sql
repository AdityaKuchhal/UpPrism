-- FT-046: the two optional questions on the done screen. Each tap saves one
-- answer straight away; a NULL argument leaves that answer as it was, so the
-- two questions save independently and a later tap changes the answer.
-- Owners and editors of the child only, and only for a completed session.
-- Engagement data only: nothing here touches assessments or domain results.
CREATE OR REPLACE FUNCTION save_activity_feedback(
    p_session_id uuid,
    p_difficulty text DEFAULT NULL,
    p_engagement text DEFAULT NULL)
RETURNS TABLE (session_id uuid, difficulty text, engagement text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
#variable_conflict use_column
DECLARE
    v_uid uuid := auth.uid();
    v_status text;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF p_difficulty IS NULL AND p_engagement IS NULL THEN
        RAISE EXCEPTION 'nothing to save' USING ERRCODE = '22023';
    END IF;
    IF p_difficulty IS NOT NULL
       AND p_difficulty NOT IN ('too_easy','just_right','too_difficult') THEN
        RAISE EXCEPTION 'unknown difficulty' USING ERRCODE = '22023';
    END IF;
    IF p_engagement IS NOT NULL
       AND p_engagement NOT IN ('low','moderate','high') THEN
        RAISE EXCEPTION 'unknown engagement' USING ERRCODE = '22023';
    END IF;

    SELECT s.status INTO v_status FROM activity_sessions s
    JOIN children c ON c.id = s.child_id AND c.is_active
    JOIN child_caregivers cc ON cc.child_id = s.child_id
    WHERE s.id = p_session_id AND cc.user_id = v_uid AND cc.is_active
      AND cc.role IN ('owner','editor')
    FOR UPDATE OF s;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'session not found' USING ERRCODE = 'P0002';
    END IF;
    IF v_status <> 'completed' THEN
        RAISE EXCEPTION 'session not finished' USING ERRCODE = '22023';
    END IF;

    RETURN QUERY
    INSERT INTO activity_feedback AS f (activity_session_id, difficulty, engagement)
    VALUES (p_session_id, p_difficulty, p_engagement)
    ON CONFLICT (activity_session_id) DO UPDATE
       SET difficulty = coalesce(EXCLUDED.difficulty, f.difficulty),
           engagement = coalesce(EXCLUDED.engagement, f.engagement)
    RETURNING f.activity_session_id, f.difficulty, f.engagement;
END; $$;

REVOKE ALL ON FUNCTION save_activity_feedback(uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION save_activity_feedback(uuid, text, text) TO authenticated;
