-- FT-043: start an activity session. Owners and editors of the child only,
-- published activities only. Repeated taps, retries and second devices get
-- the same open session back instead of a new one.

-- At most one open session per child and activity.
CREATE UNIQUE INDEX activity_sessions_one_open_per_activity
    ON activity_sessions (child_id, activity_id)
    WHERE status = 'started';

CREATE OR REPLACE FUNCTION start_activity_session(
    p_child_id          uuid,
    p_activity_id       uuid,
    p_recommendation_id uuid DEFAULT NULL
)
RETURNS TABLE (
    session_id        uuid,
    activity_id       uuid,
    recommendation_id uuid,
    started_at        timestamptz,
    resumed           boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
    v_uid uuid := auth.uid();
    v_s   activity_sessions%ROWTYPE;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;

    -- Owners and editors only. Locks the child row so two taps on Start
    -- (or two devices) can't both open a session.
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

    IF NOT EXISTS (
        SELECT 1 FROM activities a
        WHERE a.id = p_activity_id AND a.status = 'published'
    ) THEN
        RAISE EXCEPTION 'activity not available' USING ERRCODE = 'P0002';
    END IF;

    -- A recommendation, when given, must be this child's pick of this
    -- activity.
    IF p_recommendation_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM activity_recommendations r
        WHERE r.id = p_recommendation_id
          AND r.child_id = p_child_id
          AND r.activity_id = p_activity_id
    ) THEN
        RAISE EXCEPTION 'recommendation does not match'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_s
    FROM activity_sessions s
    WHERE s.child_id = p_child_id
      AND s.activity_id = p_activity_id
      AND s.status = 'started';

    IF FOUND THEN
        IF v_s.started_at > now() - interval '12 hours' THEN
            IF v_s.recommendation_id IS NULL AND p_recommendation_id IS NOT NULL THEN
                UPDATE activity_sessions SET recommendation_id = p_recommendation_id
                WHERE id = v_s.id
                RETURNING * INTO v_s;
            END IF;
            RETURN QUERY SELECT v_s.id, v_s.activity_id, v_s.recommendation_id,
                v_s.started_at, true;
            RETURN;
        END IF;
        -- Left open from an earlier day: close it and start fresh.
        UPDATE activity_sessions SET status = 'abandoned' WHERE id = v_s.id;
    END IF;

    INSERT INTO activity_sessions (child_id, activity_id, recommendation_id,
                                   performed_by_user_id, status, started_at)
    VALUES (p_child_id, p_activity_id, p_recommendation_id, v_uid,
            'started', now())
    RETURNING * INTO v_s;

    RETURN QUERY SELECT v_s.id, v_s.activity_id, v_s.recommendation_id,
        v_s.started_at, false;
END;
$$;

REVOKE ALL ON FUNCTION start_activity_session(uuid, uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION start_activity_session(uuid, uuid, uuid) TO authenticated;
