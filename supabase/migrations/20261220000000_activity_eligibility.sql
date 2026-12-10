-- FT-036: choosing activities, by fixed rules on the server. No AI.
--
-- pick_activities() is the rule set, deterministic from what it's given:
--   eligible    published, and the child's age is inside the age window
--   areas       the focus areas first, in rank order; the other areas only
--               fill in when the focus areas run out (communication has no
--               activities yet, for one)
--   difficulty  closest to the area's stage first: Emerging easy, Building
--               moderate, Consistent challenging
--   recent      activities done or suggested lately go last, not out
--   spread      one per focus area in rank order, then round again, so the
--               first pick (today's pick) is from the top focus area
--   repeats     one activity per title (the sheet repeats some titles)
--   ties        an md5 of the seed and the key: the same inputs give the same
--               picks, a new seed (a new day) gives a different order
--
-- recommend_activities() gathers those inputs for a child and saves the day's
-- picks as rule-based recommendations. Asking again for the same day returns
-- the same rows; earlier days' active ones expire.

CREATE OR REPLACE FUNCTION pick_activities(
    p_age_months   integer,
    p_domains      text[],
    p_levels       text[],
    p_focus_count  integer,
    p_recent_keys  text[],
    p_seed         text,
    p_count        integer
)
RETURNS TABLE (
    activity_id  uuid,
    activity_key text,
    domain_code  text,
    reason_code  text,
    slot         smallint
)
LANGUAGE sql
STABLE
SET search_path = public
AS $$
    WITH dom AS (
        SELECT d.code, d.prio,
               CASE d.level WHEN 'Emerging' THEN 1 WHEN 'Building' THEN 2
                            WHEN 'Consistent' THEN 3 ELSE 1 END AS target
        FROM unnest(p_domains, p_levels) WITH ORDINALITY AS d(code, level, prio)
    ),
    cand AS (
        SELECT a.id, a.activity_key, a.domain_code, a.title, dom.prio,
               (a.activity_key = ANY(coalesce(p_recent_keys, '{}'))) AS recent,
               abs(CASE a.difficulty WHEN 'easy' THEN 1 WHEN 'moderate' THEN 2 ELSE 3 END
                   - dom.target) AS gap,
               md5(p_seed || ':' || a.activity_key) AS shuffle
        FROM activities a
        JOIN dom ON dom.code = a.domain_code
        WHERE a.status = 'published'
          AND p_age_months BETWEEN a.age_min_months AND a.age_max_months
    ),
    one_per_title AS (
        SELECT DISTINCT ON (lower(c.title)) c.*
        FROM cand c
        ORDER BY lower(c.title), c.prio, c.recent, c.gap, c.shuffle
    ),
    ranked AS (
        SELECT t.*,
               row_number() OVER (PARTITION BY t.domain_code
                                  ORDER BY t.recent, t.gap, t.shuffle) AS n
        FROM one_per_title t
    )
    SELECT r.id, r.activity_key, r.domain_code,
           CASE WHEN r.prio <= p_focus_count THEN 'priority_domain' ELSE 'low_score' END,
           (row_number() OVER (ORDER BY r.prio > p_focus_count, r.n, r.prio))::smallint
    FROM ranked r
    ORDER BY r.prio > p_focus_count, r.n, r.prio
    LIMIT greatest(p_count, 0);
$$;

CREATE OR REPLACE FUNCTION recommend_activities(
    p_child_id uuid,
    p_for_date date DEFAULT current_date
)
RETURNS TABLE (
    recommendation_id uuid,
    activity_id       uuid,
    activity_key      text,
    title             text,
    domain_code       text,
    reason_code       text,
    slot              smallint,
    duration_minutes  smallint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
    v_dob        date;
    v_age        integer;
    v_assessment uuid;
    v_domains    text[];
    v_levels     text[];
    v_recent     text[];
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF NOT is_active_child_caregiver(p_child_id) THEN
        RAISE EXCEPTION 'child not found' USING ERRCODE = 'P0002';
    END IF;
    IF p_for_date IS NULL OR p_for_date NOT BETWEEN current_date - 1 AND current_date + 1 THEN
        RAISE EXCEPTION 'only today''s plan can be made' USING ERRCODE = '22023';
    END IF;

    -- One plan at a time per child.
    SELECT ch.date_of_birth INTO v_dob FROM children ch WHERE ch.id = p_child_id FOR UPDATE;

    IF NOT EXISTS (
        SELECT 1 FROM activity_recommendations r
        WHERE r.child_id = p_child_id AND r.status = 'active'
          AND r.recommended_for_date = p_for_date
    ) THEN
        v_age := child_age_months(v_dob, p_for_date);

        SELECT a.id INTO v_assessment FROM assessments a
        WHERE a.child_id = p_child_id AND a.status = 'scored'
        ORDER BY a.completed_at DESC NULLS LAST LIMIT 1;

        -- Focus areas by rank, then the rest from lowest score up.
        SELECT array_agg(x.code ORDER BY x.ord), array_agg(x.level ORDER BY x.ord)
        INTO v_domains, v_levels
        FROM (
            SELECT d.code, dr.display_level AS level,
                   CASE WHEN cp.rank IS NOT NULL THEN cp.rank
                        ELSE 10 + coalesce(dr.percentage, 100) END AS ord
            FROM unnest(ARRAY['fine_motor', 'gross_motor', 'daily_living', 'sensory',
                              'attention_play', 'cognitive', 'social_emotional',
                              'communication']) AS d(code)
            LEFT JOIN child_priorities cp
              ON cp.child_id = p_child_id AND cp.is_active AND cp.domain_code = d.code
            LEFT JOIN domain_results dr
              ON dr.assessment_id = v_assessment AND dr.domain_code = d.code
        ) x;

        IF (SELECT count(*) FROM child_priorities cp
            WHERE cp.child_id = p_child_id AND cp.is_active) <> 3 THEN
            RAISE EXCEPTION 'choose three focus areas first' USING ERRCODE = '55000';
        END IF;

        -- Done in the last 14 days, or suggested in the last 3.
        SELECT array_agg(DISTINCT a.activity_key) INTO v_recent
        FROM activities a
        WHERE a.id IN (
            SELECT s.activity_id FROM activity_sessions s
            WHERE s.child_id = p_child_id AND s.status = 'completed'
              AND s.completed_at >= p_for_date - 14
            UNION
            SELECT r.activity_id FROM activity_recommendations r
            WHERE r.child_id = p_child_id AND r.recommended_for_date >= p_for_date - 3
              AND r.recommended_for_date < p_for_date
        );

        UPDATE activity_recommendations r SET status = 'expired'
        WHERE r.child_id = p_child_id AND r.status = 'active'
          AND (r.recommended_for_date IS NULL OR r.recommended_for_date < p_for_date);

        INSERT INTO activity_recommendations (
            child_id, activity_id, assessment_id, domain_code, reason_code,
            rank_score, source, status, recommended_for_date)
        SELECT p_child_id, p.activity_id, v_assessment, p.domain_code, p.reason_code,
               p.slot, 'rules', 'active', p_for_date
        FROM pick_activities(v_age, v_domains, v_levels, 3, v_recent,
                             p_child_id::text || ':' || p_for_date::text, 5) p;
    END IF;

    RETURN QUERY
    SELECT r.id, a.id, a.activity_key, a.title, r.domain_code, r.reason_code,
           r.rank_score::smallint, a.duration_minutes
    FROM activity_recommendations r
    JOIN activities a ON a.id = r.activity_id
    WHERE r.child_id = p_child_id AND r.status = 'active'
      AND r.recommended_for_date = p_for_date
    ORDER BY r.rank_score;
END;
$$;

REVOKE ALL ON FUNCTION pick_activities(integer, text[], text[], integer, text[], text, integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION recommend_activities(uuid, date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION recommend_activities(uuid, date) TO authenticated;
