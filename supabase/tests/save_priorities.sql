-- FT-034: checks for save_priorities. Run in the SQL editor after the
-- migration. Uses the newest scored check-in, signs in as its owner for this
-- transaction only, and rolls everything back. Raises on the first failure;
-- the last line reads "save_priorities: all checks passed" otherwise.
BEGIN;

DO $$
DECLARE
    v_a        uuid;
    v_child    uuid;
    v_owner    uuid;
    v_focus    text[];
    v_building text[];
    v_strength text;
    v_ids      uuid[];
    v_got      text;
BEGIN
    SELECT a.id, a.child_id INTO v_a, v_child
    FROM assessments a WHERE a.status = 'scored'
    ORDER BY a.completed_at DESC LIMIT 1;
    SELECT c.user_id INTO v_owner FROM child_caregivers c
    WHERE c.child_id = v_child AND c.is_active AND c.role = 'owner' LIMIT 1;
    IF v_a IS NULL OR v_owner IS NULL THEN
        RAISE EXCEPTION 'no scored check-in with an owner to test with';
    END IF;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);

    SELECT array_agg(p.domain_code ORDER BY p.ord) FILTER (WHERE p.section = 'focus'),
           array_agg(p.domain_code ORDER BY p.ord) FILTER (WHERE p.section = 'still_building'),
           min(p.domain_code) FILTER (WHERE p.section = 'strengths')
    INTO v_focus, v_building, v_strength
    FROM (SELECT array_agg(domain_code) c, array_agg(percentage) pc, array_agg(display_level) l
          FROM domain_results WHERE assessment_id = v_a) r
    CROSS JOIN LATERAL place_domains(r.c, r.pc, r.l) p;

    -- Start clean for this child (rolled back at the end).
    UPDATE child_priorities SET is_active = false, ended_at = now()
    WHERE child_id = v_child AND is_active;

    -- 1. The suggestion saves as three ranked, system_suggested rows.
    SELECT string_agg(domain_code || ':' || rank || ':' || source, ' ' ORDER BY rank)
    INTO v_got FROM save_priorities(v_a, v_focus);
    IF v_got <> v_focus[1] || ':1:system_suggested ' || v_focus[2] || ':2:system_suggested '
                || v_focus[3] || ':3:system_suggested' THEN
        RAISE EXCEPTION 'suggested save: %', v_got;
    END IF;
    SELECT array_agg(id ORDER BY rank) INTO v_ids
    FROM child_priorities WHERE child_id = v_child AND is_active;

    -- 2. Saving the same again changes nothing.
    PERFORM * FROM save_priorities(v_a, v_focus);
    IF (SELECT array_agg(id ORDER BY rank) FROM child_priorities
        WHERE child_id = v_child AND is_active) IS DISTINCT FROM v_ids THEN
        RAISE EXCEPTION 'saving the same three again made new rows';
    END IF;

    -- 3. A swap with a still-building domain keeps the old rows as history.
    IF v_building IS NOT NULL THEN
        SELECT string_agg(domain_code || ':' || source, ' ' ORDER BY rank) INTO v_got
        FROM save_priorities(v_a, ARRAY[v_focus[1], v_focus[2], v_building[1]]);
        IF v_got <> v_focus[1] || ':system_suggested ' || v_focus[2] || ':system_suggested '
                    || v_building[1] || ':caregiver_selected' THEN
            RAISE EXCEPTION 'swap: %', v_got;
        END IF;
        IF (SELECT count(*) FROM child_priorities
            WHERE child_id = v_child AND NOT is_active AND ended_at IS NOT NULL
              AND domain_code = v_focus[3]) = 0 THEN
            RAISE EXCEPTION 'swap did not keep the replaced focus area as history';
        END IF;
    END IF;

    -- 4. Refused: a strength, two areas, the same area twice.
    BEGIN
        PERFORM * FROM save_priorities(v_a, ARRAY[v_focus[1], v_focus[2], v_strength]);
        RAISE EXCEPTION 'a strength was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM * FROM save_priorities(v_a, ARRAY[v_focus[1], v_focus[2]]);
        RAISE EXCEPTION 'two focus areas were accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM * FROM save_priorities(v_a, ARRAY[v_focus[1], v_focus[1], v_focus[2]]);
        RAISE EXCEPTION 'a repeated focus area was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    -- Still exactly three active after the refusals.
    IF (SELECT count(*) FROM child_priorities WHERE child_id = v_child AND is_active) <> 3 THEN
        RAISE EXCEPTION 'active focus areas are not three';
    END IF;
END;
$$;

SELECT 'save_priorities: all checks passed' AS result;
ROLLBACK;
