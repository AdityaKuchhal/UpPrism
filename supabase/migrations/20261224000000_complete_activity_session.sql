-- FT-045: finish an activity session. Owners and editors of the child only.
-- Completing is recorded once: asking again returns the same completion.
-- Engagement data only: nothing here touches assessments or domain results.
-- The pick a session came from shows as done through the session's
-- recommendation_id (get_dashboard_home), so its row stays 'active' and
-- today's list doesn't change.

CREATE OR REPLACE FUNCTION complete_activity_session(p_session_id uuid)
RETURNS TABLE (
    session_id        uuid,
    activity_id       uuid,
    started_at        timestamptz,
    completed_at      timestamptz,
    duration_seconds  integer,
    already_completed boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
    v_uid  uuid := auth.uid();
    v_s    activity_sessions%ROWTYPE;
    v_done boolean;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;

    -- Locks the session so two taps on Finish can't both complete it.
    SELECT s.* INTO v_s
    FROM activity_sessions s
    JOIN children c ON c.id = s.child_id AND c.is_active
    JOIN child_caregivers cc ON cc.child_id = s.child_id
    WHERE s.id = p_session_id
      AND cc.user_id = v_uid
      AND cc.is_active
      AND cc.role IN ('owner', 'editor')
    FOR UPDATE OF s;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'session not found' USING ERRCODE = 'P0002';
    END IF;

    v_done := v_s.status = 'completed';
    IF NOT v_done THEN
        IF v_s.status <> 'started' THEN
            RAISE EXCEPTION 'session is closed' USING ERRCODE = '22023';
        END IF;
        UPDATE activity_sessions
        SET status = 'completed', completed_at = now()
        WHERE id = v_s.id
        RETURNING * INTO v_s;
    END IF;

    RETURN QUERY SELECT v_s.id, v_s.activity_id, v_s.started_at,
        v_s.completed_at,
        greatest(0, extract(epoch FROM v_s.completed_at - v_s.started_at))::integer,
        v_done;
END;
$$;

REVOKE ALL ON FUNCTION complete_activity_session(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION complete_activity_session(uuid) TO authenticated;
