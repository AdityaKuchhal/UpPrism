-- FT-040: what the home dashboard needs for one child, in one read.
--
-- dashboard_home(child, day, utc offset) returns a small jsonb:
--   child          id, name, gender, age in months on that day
--   focus_areas    the three active focus areas by rank, with the level
--                  from the latest scored check-in
--   today          that day's active picks by slot, each marked done when
--                  a completed session exists for it; done/total counts;
--                  planned = false when the day has no picks yet (the app
--                  then calls recommend_activities, FT-036)
--   week           Monday to Sunday around that day, completions per day
--   recent         last 5 completed sessions, newest first
--   stats          completions this week and in all
--
-- Read only: it writes nothing, and nothing here touches scores. Days are
-- the parent's local days (p_utc_offset_minutes, e.g. -300 for Toronto in
-- winter). No AI fields: the summary (FT-037) is fetched on its own, so
-- the dashboard works without it.

CREATE OR REPLACE FUNCTION dashboard_home(
    p_child_id uuid,
    p_for_date date DEFAULT current_date,
    p_utc_offset_minutes integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_child      children%ROWTYPE;
    v_assessment uuid;
    v_offset     interval;
    v_monday     date;
    v_focus      jsonb;
    v_today      jsonb;
    v_week       jsonb;
    v_recent     jsonb;
    v_total      integer;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF NOT is_active_child_caregiver(p_child_id) THEN
        RAISE EXCEPTION 'child not found' USING ERRCODE = 'P0002';
    END IF;
    IF p_for_date IS NULL OR p_for_date NOT BETWEEN current_date - 1 AND current_date + 1 THEN
        RAISE EXCEPTION 'only today can be shown' USING ERRCODE = '22023';
    END IF;
    IF p_utc_offset_minutes IS NULL OR p_utc_offset_minutes NOT BETWEEN -840 AND 840 THEN
        RAISE EXCEPTION 'utc offset out of range' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_child FROM children WHERE id = p_child_id;
    v_offset := make_interval(mins => p_utc_offset_minutes);
    v_monday := p_for_date - (extract(isodow FROM p_for_date)::integer - 1);

    SELECT a.id INTO v_assessment FROM assessments a
    WHERE a.child_id = p_child_id AND a.status = 'scored'
    ORDER BY a.completed_at DESC NULLS LAST LIMIT 1;

    SELECT coalesce(jsonb_agg(jsonb_build_object(
               'domain_code', cp.domain_code,
               'rank', cp.rank,
               'display_level', dr.display_level
           ) ORDER BY cp.rank), '[]'::jsonb)
    INTO v_focus
    FROM child_priorities cp
    LEFT JOIN domain_results dr
      ON dr.assessment_id = v_assessment AND dr.domain_code = cp.domain_code
    WHERE cp.child_id = p_child_id AND cp.is_active;

    SELECT coalesce(jsonb_agg(jsonb_build_object(
               'recommendation_id', r.id,
               'activity_id', a.id,
               'activity_key', a.activity_key,
               'title', a.title,
               'domain_code', r.domain_code,
               'reason_code', r.reason_code,
               'slot', r.rank_score::smallint,
               'duration_minutes', a.duration_minutes,
               'difficulty', a.difficulty,
               'done', EXISTS (
                   SELECT 1 FROM activity_sessions s
                   WHERE s.recommendation_id = r.id AND s.status = 'completed')
           ) ORDER BY r.rank_score, r.id), '[]'::jsonb)
    INTO v_today
    FROM activity_recommendations r
    JOIN activities a ON a.id = r.activity_id
    WHERE r.child_id = p_child_id AND r.status = 'active'
      AND r.recommended_for_date = p_for_date;

    SELECT jsonb_agg(jsonb_build_object(
               'date', d.day,
               'completed', (
                   SELECT count(*) FROM activity_sessions s
                   WHERE s.child_id = p_child_id AND s.status = 'completed'
                     AND (s.completed_at AT TIME ZONE 'UTC' + v_offset)::date = d.day)
           ) ORDER BY d.day)
    INTO v_week
    FROM generate_series(v_monday, v_monday + 6, interval '1 day') AS g(ts),
         LATERAL (SELECT g.ts::date AS day) d;

    SELECT coalesce(jsonb_agg(x.item ORDER BY x.completed_at DESC), '[]'::jsonb)
    INTO v_recent
    FROM (
        SELECT s.completed_at, jsonb_build_object(
                   'session_id', s.id,
                   'activity_id', a.id,
                   'title', a.title,
                   'domain_code', a.domain_code,
                   'completed_at', s.completed_at
               ) AS item
        FROM activity_sessions s
        JOIN activities a ON a.id = s.activity_id
        WHERE s.child_id = p_child_id AND s.status = 'completed'
        ORDER BY s.completed_at DESC, s.id
        LIMIT 5
    ) x;

    SELECT count(*) INTO v_total FROM activity_sessions s
    WHERE s.child_id = p_child_id AND s.status = 'completed';

    RETURN jsonb_build_object(
        'child', jsonb_build_object(
            'id', v_child.id,
            'name', v_child.preferred_name,
            'gender', v_child.gender,
            'age_months', child_age_months(v_child.date_of_birth, p_for_date)
        ),
        'focus_areas', v_focus,
        'today', jsonb_build_object(
            'date', p_for_date,
            'planned', jsonb_array_length(v_today) > 0,
            'activities', v_today,
            'done', (SELECT count(*) FROM jsonb_array_elements(v_today) e
                     WHERE (e ->> 'done')::boolean),
            'total', jsonb_array_length(v_today)
        ),
        'week', v_week,
        'recent', v_recent,
        'stats', jsonb_build_object(
            'completed_this_week', (SELECT sum((w ->> 'completed')::integer)
                                    FROM jsonb_array_elements(v_week) w),
            'completed_total', v_total
        )
    );
END;
$$;

REVOKE ALL ON FUNCTION dashboard_home(uuid, date, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION dashboard_home(uuid, date, integer) TO authenticated;
