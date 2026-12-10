-- FT-034: save the three focus areas the parent picked on the results.
--
-- save_priorities(assessment_id, domains) makes exactly three active
-- child_priorities, ranked 1 to 3 in the order given. Each one must be a
-- suggested focus area or still building in that check-in (suggest_priorities,
-- FT-033); strengths can't be picked.
--
-- Saving the same three in the same order again changes nothing. Saving a
-- different set ends the active rows (is_active false, ended_at now) and adds
-- new ones, so earlier choices stay as history. source is system_suggested
-- when the domain was suggested at that rank, otherwise caregiver_selected.
-- Owners and editors can save; viewers can't.

CREATE OR REPLACE FUNCTION save_priorities(p_assessment_id uuid, p_domains text[])
RETURNS TABLE (domain_code text, rank smallint, source text, created_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
    v_uid  uuid := auth.uid();
    v_a    assessments%ROWTYPE;
    v_same      boolean;
    v_allowed   text[];
    v_suggested text[];
    v_placed    bigint;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_a FROM assessments a WHERE a.id = p_assessment_id;
    IF NOT FOUND OR NOT is_active_child_caregiver(v_a.child_id) THEN
        RAISE EXCEPTION 'assessment not found' USING ERRCODE = 'P0002';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM child_caregivers c
        WHERE c.child_id = v_a.child_id AND c.user_id = v_uid
          AND c.is_active AND c.role IN ('owner', 'editor')
    ) THEN
        RAISE EXCEPTION 'only owners and editors can choose focus areas' USING ERRCODE = '42501';
    END IF;
    IF v_a.status <> 'scored' THEN
        RAISE EXCEPTION 'assessment is not scored' USING ERRCODE = '55000';
    END IF;

    IF coalesce(array_length(p_domains, 1), 0) <> 3
       OR (SELECT count(DISTINCT d) FROM unnest(p_domains) d) <> 3 THEN
        RAISE EXCEPTION 'pick exactly three different focus areas' USING ERRCODE = '22023';
    END IF;

    -- One save at a time per child.
    PERFORM 1 FROM children ch WHERE ch.id = v_a.child_id FOR UPDATE;

    -- The FT-033 placement for this check-in: what may be picked, and the
    -- suggested focus areas in rank order.
    SELECT array_agg(p.domain_code) FILTER (WHERE p.section IN ('focus', 'still_building')),
           array_agg(p.domain_code ORDER BY p.focus_rank) FILTER (WHERE p.section = 'focus'),
           count(*)
    INTO v_allowed, v_suggested, v_placed
    FROM (
        SELECT array_agg(x.domain_code) c, array_agg(x.percentage) pc,
               array_agg(x.display_level) l
        FROM domain_results x WHERE x.assessment_id = v_a.id
    ) r
    CROSS JOIN LATERAL place_domains(r.c, r.pc, r.l) p;

    IF v_placed <> 8 THEN
        RAISE EXCEPTION 'check-in does not have all eight domains' USING ERRCODE = '22023';
    END IF;
    IF NOT p_domains <@ v_allowed THEN
        RAISE EXCEPTION 'strengths can''t be focus areas' USING ERRCODE = '22023';
    END IF;

    SELECT count(*) = 3 AND (
               SELECT count(*) FROM child_priorities cp2
               WHERE cp2.child_id = v_a.child_id AND cp2.is_active) = 3
    INTO v_same
    FROM unnest(p_domains) WITH ORDINALITY AS d(code, n)
    JOIN child_priorities cp
      ON cp.child_id = v_a.child_id AND cp.is_active
     AND cp.domain_code = d.code AND cp.rank = d.n;

    IF NOT v_same THEN
        UPDATE child_priorities cp
        SET is_active = false, ended_at = now()
        WHERE cp.child_id = v_a.child_id AND cp.is_active;

        INSERT INTO child_priorities (child_id, domain_code, rank, source)
        SELECT v_a.child_id, d.code, d.n,
               CASE WHEN v_suggested[d.n] = d.code
                    THEN 'system_suggested' ELSE 'caregiver_selected' END
        FROM unnest(p_domains) WITH ORDINALITY AS d(code, n);

        INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
        VALUES (v_uid, 'priorities.saved', 'child', v_a.child_id,
                jsonb_build_object('assessment_id', v_a.id, 'domains', to_jsonb(p_domains)));
    END IF;

    RETURN QUERY
    SELECT cp.domain_code, cp.rank, cp.source, cp.created_at
    FROM child_priorities cp
    WHERE cp.child_id = v_a.child_id AND cp.is_active
    ORDER BY cp.rank;
END;
$$;

REVOKE ALL ON FUNCTION save_priorities(uuid, text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION save_priorities(uuid, text[]) TO authenticated;
