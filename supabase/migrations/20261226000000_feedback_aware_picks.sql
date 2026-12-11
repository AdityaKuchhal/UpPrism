-- FT-047: the last difficulty answer in an area moves that area's target
-- difficulty for the next plan. Fixed rules, no AI:
--   too easy       a step above what was done (never below the area's stage)
--   too hard       a step below what was done (never above the area's stage)
--   just right     the same level as what was done
-- Only answers from the last 28 days count, newest per area. Each pick from
-- an adjusted area says why in reason_text. Feedback only changes which
-- activities come first; assessments and domain results are never touched.

DROP FUNCTION IF EXISTS pick_activities(integer, text[], text[], integer, text[], text, integer);

CREATE FUNCTION pick_activities(
    p_age_months   integer,
    p_domains      text[],
    p_levels       text[],
    p_focus_count  integer,
    p_recent_keys  text[],
    p_seed         text,
    p_count        integer,
    p_targets      integer[] DEFAULT NULL   -- per area, 1 easy .. 3 challenging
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
               coalesce(p_targets[d.prio],
                        CASE d.level WHEN 'Emerging' THEN 1 WHEN 'Building' THEN 2
                                     WHEN 'Consistent' THEN 3 ELSE 1 END) AS target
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

-- Per area (in p_domains order): the adjusted target and the answer behind
-- it, from the child's newest difficulty answer in that area.
CREATE OR REPLACE FUNCTION feedback_targets(
    p_child_id uuid,
    p_domains  text[],
    p_levels   text[],
    p_for_date date
)
RETURNS TABLE (targets integer[], answers text[])
LANGUAGE sql
STABLE
SET search_path = public
AS $$
    WITH last_answer AS (
        SELECT DISTINCT ON (a.domain_code)
               a.domain_code, f.difficulty,
               CASE a.difficulty WHEN 'easy' THEN 1 WHEN 'moderate' THEN 2 ELSE 3 END AS done_level
        FROM activity_feedback f
        JOIN activity_sessions s ON s.id = f.activity_session_id
        JOIN activities a ON a.id = s.activity_id
        WHERE s.child_id = p_child_id AND s.status = 'completed'
          AND f.difficulty IN ('too_easy', 'just_right', 'too_difficult')
          AND s.completed_at >= p_for_date - 28
          AND s.completed_at < p_for_date + 1
        ORDER BY a.domain_code, s.completed_at DESC
    ),
    per_area AS (
        SELECT d.ord, la.difficulty,
               CASE d.level WHEN 'Emerging' THEN 1 WHEN 'Building' THEN 2
                            WHEN 'Consistent' THEN 3 ELSE 1 END AS base,
               la.done_level
        FROM unnest(p_domains, p_levels) WITH ORDINALITY AS d(code, level, ord)
        LEFT JOIN last_answer la ON la.domain_code = d.code
    )
    SELECT array_agg(CASE p.difficulty
                         WHEN 'too_easy'      THEN greatest(p.base, least(p.done_level + 1, 3))
                         WHEN 'too_difficult' THEN least(p.base, greatest(p.done_level - 1, 1))
                         WHEN 'just_right'    THEN p.done_level
                     END ORDER BY p.ord),
           array_agg(p.difficulty ORDER BY p.ord)
    FROM per_area p;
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
    v_targets    integer[];
    v_answers    text[];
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

        -- FT-047: feedback moves each area's target difficulty.
        SELECT ft.targets, ft.answers INTO v_targets, v_answers
        FROM feedback_targets(p_child_id, v_domains, v_levels, p_for_date) ft;

        UPDATE activity_recommendations r SET status = 'expired'
        WHERE r.child_id = p_child_id AND r.status = 'active'
          AND (r.recommended_for_date IS NULL OR r.recommended_for_date < p_for_date);

        INSERT INTO activity_recommendations (
            child_id, activity_id, assessment_id, domain_code, reason_code,
            reason_text, rank_score, source, status, recommended_for_date)
        SELECT p_child_id, p.activity_id, v_assessment, p.domain_code, p.reason_code,
               CASE v_answers[array_position(v_domains, p.domain_code)]
                   WHEN 'too_easy' THEN
                       'A little harder: the last activity in this area felt too easy.'
                   WHEN 'too_difficult' THEN
                       'A little easier: the last activity in this area felt too hard.'
                   WHEN 'just_right' THEN
                       'Same level: the last activity in this area felt just right.'
               END,
               p.slot, 'rules', 'active', p_for_date
        FROM pick_activities(v_age, v_domains, v_levels, 3, v_recent,
                             p_child_id::text || ':' || p_for_date::text, 5,
                             v_targets) p;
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

REVOKE ALL ON FUNCTION pick_activities(integer, text[], text[], integer, text[], text, integer, integer[]) FROM PUBLIC;
REVOKE ALL ON FUNCTION feedback_targets(uuid, text[], text[], date) FROM PUBLIC;
REVOKE ALL ON FUNCTION recommend_activities(uuid, date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION recommend_activities(uuid, date) TO authenticated;
