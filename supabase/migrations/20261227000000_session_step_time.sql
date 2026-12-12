-- FT-045 follow-up: a session's duration is the time spent on the steps,
-- not the time since it was opened. A session left open and finished hours
-- later no longer logs the gap. The app counts step time and sends it on
-- Finish; it's saved once, never more than the time since the session
-- started. Sessions finished without it keep the old start-to-finish time.

ALTER TABLE activity_sessions
    ADD COLUMN IF NOT EXISTS active_seconds integer CHECK (active_seconds >= 0);

DROP FUNCTION IF EXISTS complete_activity_session(uuid);

CREATE FUNCTION complete_activity_session(
    p_session_id     uuid,
    p_active_seconds integer DEFAULT NULL
)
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
    v_wall integer;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF p_active_seconds < 0 THEN
        RAISE EXCEPTION 'step time can''t be negative' USING ERRCODE = '22023';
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
        v_wall := greatest(0, extract(epoch FROM now() - v_s.started_at))::integer;
        UPDATE activity_sessions
        SET status = 'completed', completed_at = now(),
            active_seconds = least(p_active_seconds, v_wall)
        WHERE id = v_s.id
        RETURNING * INTO v_s;
    END IF;

    RETURN QUERY SELECT v_s.id, v_s.activity_id, v_s.started_at,
        v_s.completed_at,
        coalesce(v_s.active_seconds,
                 greatest(0, extract(epoch FROM v_s.completed_at - v_s.started_at))::integer),
        v_done;
END;
$$;

REVOKE ALL ON FUNCTION complete_activity_session(uuid, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION complete_activity_session(uuid, integer) TO authenticated;
