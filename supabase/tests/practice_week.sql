-- FT-051: practice_week on a fresh child, as the newest parent who gave
-- child-data consent, rolled back. Run after the migration. Raises on the
-- first failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_owner uuid;
    v_child uuid := gen_random_uuid();
    v_other uuid := gen_random_uuid();
    v_fine  uuid[];
    v_comm  uuid;
    v_acts  uuid[];
    v_s     uuid;
    v_today date := (now() AT TIME ZONE 'UTC')::date;
    v_w     jsonb;
    v_d1    text;
    v_d2    text;
    v_d3    text;
BEGIN
    SELECT uc.user_id INTO v_owner FROM user_consents uc
    WHERE uc.consent_type = 'child_data' ORDER BY uc.accepted_at DESC LIMIT 1;
    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
    PERFORM create_child_profile(v_child, 'Weektest',
        (current_date - interval '3 years')::date, 'boy', 'father');

    -- Areas from what is published: d1 has two activities, d2 another one,
    -- d3 is a focus area nothing gets done in.
    SELECT domain_code INTO v_d1 FROM activities WHERE status = 'published'
    GROUP BY domain_code HAVING count(*) >= 2 ORDER BY domain_code LIMIT 1;
    SELECT domain_code INTO v_d2 FROM activities WHERE status = 'published'
      AND domain_code <> v_d1 GROUP BY domain_code ORDER BY domain_code LIMIT 1;
    SELECT c INTO v_d3 FROM unnest(ARRAY['fine_motor','gross_motor','daily_living','sensory',
        'attention_play','cognitive','social_emotional','communication']) c
    WHERE c NOT IN (v_d1, v_d2) LIMIT 1;
    IF v_d1 IS NULL OR v_d2 IS NULL THEN
        RAISE EXCEPTION 'not enough published activities to test with';
    END IF;
    SELECT array_agg(id) INTO v_fine FROM (
        SELECT id FROM activities WHERE status = 'published' AND domain_code = v_d1
        ORDER BY id LIMIT 2) x;
    SELECT id INTO v_comm FROM activities
    WHERE status = 'published' AND domain_code = v_d2 ORDER BY id LIMIT 1;

    INSERT INTO child_priorities (child_id, domain_code, rank, source, is_active)
    VALUES (v_child, v_d1, 1, 'system_suggested', true),
           (v_child, v_d3, 2, 'system_suggested', true);

    -- Three done today (two in d1, one in d2), one done last week, and one
    -- still open.
    v_acts := v_fine || v_comm || v_fine[1];
    FOR i IN 1..4 LOOP
        SELECT session_id INTO v_s FROM start_activity_session(v_child, v_acts[i]);
        UPDATE activity_sessions SET started_at = now() - interval '10 minutes' WHERE id = v_s;
        PERFORM complete_activity_session(v_s, 60 * i);
        IF i = 4 THEN
            UPDATE activity_sessions SET completed_at = now() - interval '8 days' WHERE id = v_s;
        END IF;
    END LOOP;
    PERFORM start_activity_session(v_child, v_comm);

    v_w := practice_week(v_child, v_today, 0);

    -- 1. Seven days from Monday; today holds the three.
    IF jsonb_array_length(v_w->'days') <> 7
       OR (v_w->>'monday')::date <> v_today - (extract(isodow FROM v_today)::int - 1)
       OR (v_w->'days'->(extract(isodow FROM v_today)::int - 1)->>'completed')::int <> 3 THEN
        RAISE EXCEPTION 'days: %', v_w->'days';
    END IF;

    -- 2. Totals leave out last week and the open one.
    IF (v_w->>'completed')::int <> 3 OR (v_w->>'seconds')::int <> 360 THEN
        RAISE EXCEPTION 'totals: % / %', v_w->>'completed', v_w->>'seconds';
    END IF;

    -- 3. Focus areas by rank, with zero kept.
    IF v_w->'focus_areas' <> jsonb_build_array(
           jsonb_build_object('domain_code', v_d1, 'completed', 2),
           jsonb_build_object('domain_code', v_d3, 'completed', 0)) THEN
        RAISE EXCEPTION 'focus areas: %', v_w->'focus_areas';
    END IF;

    -- 4. Someone else's child is refused, and so is another week.
    BEGIN
        PERFORM practice_week(v_other, v_today, 0);
        RAISE EXCEPTION 'other child allowed';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;
    BEGIN
        PERFORM practice_week(v_child, v_today - 10, 0);
        RAISE EXCEPTION 'old week allowed';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
END $$;

ROLLBACK;
