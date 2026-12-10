-- FT-036: checks for pick_activities and recommend_activities. Run in the SQL
-- editor after the migration. Rolls everything back. Raises on the first
-- failure; the last line reads "activity_eligibility: all checks passed".
BEGIN;

DO $$
DECLARE
    v_all  text[] := ARRAY['cognitive', 'sensory', 'fine_motor', 'gross_motor',
                           'daily_living', 'attention_play', 'social_emotional',
                           'communication'];
    v_lvl  text[] := ARRAY['Emerging', 'Building', 'Consistent', 'Building',
                           'Building', 'Building', 'Building', 'Building'];
    v_a    text;
    v_b    text;
    v_first text;
    v_child uuid;
    v_owner uuid;
    v_ids  uuid[];
BEGIN
    -- 1. Only published activities whose age window holds the child's age.
    IF EXISTS (
        SELECT 1 FROM pick_activities(30, v_all, v_lvl, 3, NULL, 's', 5) p
        JOIN activities a ON a.id = p.activity_id
        WHERE a.status <> 'published' OR 30 NOT BETWEEN a.age_min_months AND a.age_max_months
    ) THEN
        RAISE EXCEPTION 'an ineligible activity was picked';
    END IF;
    IF EXISTS (SELECT 1 FROM pick_activities(6, v_all, v_lvl, 3, NULL, 's', 5)) THEN
        RAISE EXCEPTION 'picked activities for a 6 month old';
    END IF;

    -- 2. Focus areas first, one each in rank order, then round again.
    SELECT string_agg(domain_code, ' ' ORDER BY slot) INTO v_a
    FROM pick_activities(30, v_all, v_lvl, 3, NULL, 's', 5);
    IF v_a <> 'cognitive sensory fine_motor cognitive sensory' THEN
        RAISE EXCEPTION 'spread across focus areas: %', v_a;
    END IF;
    IF EXISTS (SELECT 1 FROM pick_activities(30, v_all, v_lvl, 3, NULL, 's', 5)
               WHERE reason_code <> 'priority_domain') THEN
        RAISE EXCEPTION 'a focus pick has the wrong reason';
    END IF;

    -- 3. A focus area with no activities (communication) leaves the others to fill.
    SELECT string_agg(domain_code, ' ' ORDER BY slot) INTO v_a
    FROM pick_activities(30, ARRAY['communication', 'cognitive', 'sensory', 'fine_motor'],
                         ARRAY['Emerging', 'Building', 'Building', 'Building'], 3, NULL, 's', 5);
    IF v_a <> 'cognitive sensory cognitive sensory cognitive' THEN
        RAISE EXCEPTION 'empty focus area: %', v_a;
    END IF;
    -- Only when the focus areas have nothing do other areas come in.
    SELECT string_agg(domain_code || ':' || reason_code, ' ' ORDER BY slot) INTO v_a
    FROM pick_activities(30, ARRAY['communication', 'cognitive'],
                         ARRAY['Emerging', 'Building'], 1, NULL, 's', 2);
    IF v_a <> 'cognitive:low_score cognitive:low_score' THEN
        RAISE EXCEPTION 'fallback: %', v_a;
    END IF;

    -- 4. Difficulty follows the stage: Emerging cognitive starts easy,
    -- Consistent fine motor starts challenging.
    IF (SELECT a.difficulty FROM pick_activities(30, v_all, v_lvl, 3, NULL, 's', 5) p
        JOIN activities a ON a.id = p.activity_id WHERE p.slot = 1) <> 'easy'
       OR (SELECT a.difficulty FROM pick_activities(30, v_all, v_lvl, 3, NULL, 's', 5) p
           JOIN activities a ON a.id = p.activity_id WHERE p.slot = 3) <> 'challenging' THEN
        RAISE EXCEPTION 'difficulty does not follow the stage';
    END IF;

    -- 5. Same inputs, same picks. A recent activity drops back.
    SELECT string_agg(activity_key, ' ' ORDER BY slot) INTO v_a
    FROM pick_activities(30, v_all, v_lvl, 3, NULL, 's', 5);
    SELECT string_agg(activity_key, ' ' ORDER BY slot) INTO v_b
    FROM pick_activities(30, v_all, v_lvl, 3, NULL, 's', 5);
    IF v_a <> v_b THEN
        RAISE EXCEPTION 'same inputs gave different picks';
    END IF;
    v_first := split_part(v_a, ' ', 1);
    IF EXISTS (SELECT 1 FROM pick_activities(30, v_all, v_lvl, 3, ARRAY[v_first], 's', 5)
               WHERE activity_key = v_first) THEN
        RAISE EXCEPTION 'a recent activity was picked again ahead of new ones';
    END IF;

    -- 6. One child's day: five saved picks, the same ones when asked again.
    SELECT cp.child_id INTO v_child FROM child_priorities cp
    WHERE cp.is_active GROUP BY cp.child_id HAVING count(*) = 3 LIMIT 1;
    SELECT c.user_id INTO v_owner FROM child_caregivers c
    WHERE c.child_id = v_child AND c.is_active LIMIT 1;
    IF v_owner IS NULL THEN
        RAISE EXCEPTION 'no child with three focus areas to test with';
    END IF;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);

    SELECT array_agg(recommendation_id ORDER BY slot) INTO v_ids
    FROM recommend_activities(v_child, current_date);
    IF coalesce(array_length(v_ids, 1), 0) = 0 THEN
        RAISE EXCEPTION 'no plan for the child';
    END IF;
    IF (SELECT array_agg(recommendation_id ORDER BY slot)
        FROM recommend_activities(v_child, current_date)) IS DISTINCT FROM v_ids THEN
        RAISE EXCEPTION 'asking again made a new plan';
    END IF;
    IF (SELECT count(*) FROM activity_recommendations
        WHERE child_id = v_child AND recommended_for_date = current_date) <> array_length(v_ids, 1) THEN
        RAISE EXCEPTION 'duplicate recommendation rows';
    END IF;

    -- Tomorrow expires today's and avoids repeating them.
    PERFORM * FROM recommend_activities(v_child, current_date + 1);
    IF EXISTS (SELECT 1 FROM activity_recommendations
               WHERE id = ANY(v_ids) AND status <> 'expired') THEN
        RAISE EXCEPTION 'yesterday''s plan did not expire';
    END IF;
    IF (SELECT count(*) FROM activity_recommendations
        WHERE child_id = v_child AND recommended_for_date = current_date + 1
          AND activity_id IN (SELECT activity_id FROM activity_recommendations
                              WHERE id = ANY(v_ids))) > 1 THEN
        RAISE EXCEPTION 'tomorrow repeats today';
    END IF;

    BEGIN
        PERFORM * FROM recommend_activities(v_child, current_date + 30);
        RAISE EXCEPTION 'a plan far in the future was made';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
END;
$$;

SELECT 'activity_eligibility: all checks passed' AS result;
ROLLBACK;
