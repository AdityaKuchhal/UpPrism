-- FT-051: this week's practice for one child, for Progress > Practice.
--
-- Monday to Sunday in the caregiver's own time zone (same rule as the Home
-- week strip): completed activities per day, minutes together (time on the
-- steps, as in Recent) and how many were done in each current focus area.
-- Counts only. Nothing here is turned into a developmental score.
--
-- Active caregivers of the child only. Read only.

CREATE OR REPLACE FUNCTION practice_week(
    p_child_id uuid,
    p_for_date date DEFAULT current_date,
    p_utc_offset_minutes integer DEFAULT 0)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_offset interval;
    v_monday date;
    v_days   jsonb;
    v_areas  jsonb;
    v_count  integer;
    v_secs   integer;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF NOT is_active_child_caregiver(p_child_id) THEN
        RAISE EXCEPTION 'child not found' USING ERRCODE = 'P0002';
    END IF;
    IF p_for_date IS NULL OR p_for_date NOT BETWEEN current_date - 1 AND current_date + 1 THEN
        RAISE EXCEPTION 'only this week can be shown' USING ERRCODE = '22023';
    END IF;
    IF p_utc_offset_minutes IS NULL OR p_utc_offset_minutes NOT BETWEEN -840 AND 840 THEN
        RAISE EXCEPTION 'utc offset out of range' USING ERRCODE = '22023';
    END IF;

    v_offset := make_interval(mins => p_utc_offset_minutes);
    v_monday := p_for_date - (extract(isodow FROM p_for_date)::integer - 1);

    WITH w AS (
        SELECT a.domain_code,
               (s.completed_at AT TIME ZONE 'UTC' + v_offset)::date AS day,
               coalesce(s.active_seconds,
                        greatest(0, extract(epoch FROM s.completed_at - s.started_at))::integer) AS secs
        FROM activity_sessions s
        JOIN activities a ON a.id = s.activity_id
        WHERE s.child_id = p_child_id AND s.status = 'completed'
          AND (s.completed_at AT TIME ZONE 'UTC' + v_offset)::date
              BETWEEN v_monday AND v_monday + 6
    )
    SELECT
        (SELECT jsonb_agg(jsonb_build_object(
                    'date', v_monday + i,
                    'completed', (SELECT count(*) FROM w WHERE w.day = v_monday + i)
                ) ORDER BY i)
         FROM generate_series(0, 6) i),
        (SELECT coalesce(jsonb_agg(jsonb_build_object(
                    'domain_code', cp.domain_code,
                    'completed', (SELECT count(*) FROM w WHERE w.domain_code = cp.domain_code)
                ) ORDER BY cp.rank), '[]'::jsonb)
         FROM child_priorities cp
         WHERE cp.child_id = p_child_id AND cp.is_active),
        (SELECT count(*) FROM w),
        (SELECT coalesce(sum(secs), 0) FROM w)
    INTO v_days, v_areas, v_count, v_secs;

    RETURN jsonb_build_object(
        'monday', v_monday,
        'days', v_days,
        'completed', v_count,
        'seconds', v_secs,
        'focus_areas', v_areas);
END; $$;

REVOKE ALL ON FUNCTION practice_week(uuid, date, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION practice_week(uuid, date, integer) TO authenticated;
