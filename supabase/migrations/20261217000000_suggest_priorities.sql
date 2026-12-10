-- FT-033: suggested priorities, decided on the server.
--
-- Every domain of a scored check-in goes to one section:
--   focus           the three lowest percentages, ranked 1 to 3. Always
--                   three, even when fewer than three are Emerging.
--   still_building  the rest, unless Consistent
--   strengths       the rest that are Consistent. The threshold is the
--                   scoring version's top band (71% on scoring v2), so it
--                   changes with a new scoring version, not here.
--
-- Ties: lower percentage first, then questionnaire order (fine motor,
-- gross motor, daily living, sensory, attention & play, cognitive,
-- social & emotional, communication). The same results always give the
-- same suggestion.
--
-- Only suggests. Nothing is saved; the parent can swap focus areas and
-- FT-034 saves what they pick. Returns domain codes and stages only.

CREATE OR REPLACE FUNCTION place_domains(
    p_codes      text[],
    p_percentage numeric[],
    p_levels     text[]
)
RETURNS TABLE (domain_code text, section text, focus_rank smallint, ord smallint)
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT d.code,
           CASE
               WHEN d.n <= 3 THEN 'focus'
               WHEN d.level = 'Consistent' THEN 'strengths'
               ELSE 'still_building'
           END,
           CASE WHEN d.n <= 3 THEN d.n::smallint END,
           d.n::smallint
    FROM (
        SELECT u.code, u.level,
               row_number() OVER (
                   ORDER BY u.pct,
                            array_position(ARRAY[
                                'fine_motor', 'gross_motor', 'daily_living', 'sensory',
                                'attention_play', 'cognitive', 'social_emotional',
                                'communication'
                            ], u.code),
                            u.code
               ) AS n
        FROM unnest(p_codes, p_percentage, p_levels) AS u(code, pct, level)
    ) d
    ORDER BY d.n;
$$;

CREATE OR REPLACE FUNCTION suggest_priorities(p_assessment_id uuid)
RETURNS TABLE (
    domain_code   text,
    raw_score     numeric,
    max_score     numeric,
    percentage    numeric,
    display_level text,
    explanation   text,
    section       text,
    focus_rank    smallint
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
    v_a assessments%ROWTYPE;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_a FROM assessments a WHERE a.id = p_assessment_id;
    IF NOT FOUND OR NOT is_active_child_caregiver(v_a.child_id) THEN
        RAISE EXCEPTION 'assessment not found' USING ERRCODE = 'P0002';
    END IF;
    IF v_a.status <> 'scored' THEN
        RAISE EXCEPTION 'assessment is not scored' USING ERRCODE = '55000';
    END IF;
    IF (SELECT count(DISTINCT dr.domain_code) FROM domain_results dr
        WHERE dr.assessment_id = v_a.id) <> 8 THEN
        RAISE EXCEPTION 'check-in does not have all eight domains' USING ERRCODE = '22023';
    END IF;

    RETURN QUERY
    SELECT dr.domain_code, dr.raw_score, dr.max_score, dr.percentage,
           dr.display_level, dr.explanation, p.section, p.focus_rank
    FROM (
        SELECT array_agg(x.domain_code) AS codes,
               array_agg(x.percentage) AS pcts,
               array_agg(x.display_level) AS levels
        FROM domain_results x
        WHERE x.assessment_id = v_a.id
    ) r
    CROSS JOIN LATERAL place_domains(r.codes, r.pcts, r.levels) p
    JOIN domain_results dr
      ON dr.assessment_id = v_a.id AND dr.domain_code = p.domain_code
    ORDER BY p.ord;
END;
$$;

REVOKE ALL ON FUNCTION place_domains(text[], numeric[], text[]) FROM PUBLIC;
REVOKE ALL ON FUNCTION suggest_priorities(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION suggest_priorities(uuid) TO authenticated;
