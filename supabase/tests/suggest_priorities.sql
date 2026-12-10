-- FT-033: checks for place_domains (suggested priorities). Run in the SQL
-- editor after the migration; it raises on the first wrong placement and
-- changes nothing.
DO $$
DECLARE
    codes text[] := ARRAY['fine_motor','gross_motor','daily_living','sensory',
                          'attention_play','cognitive','social_emotional','communication'];
    got text;
BEGIN
    -- Mixed stages: three lowest are focus, Building is still building,
    -- Consistent is a strength.
    SELECT string_agg(domain_code || ':' || section || coalesce(':' || focus_rank, ''), ' ' ORDER BY ord)
    INTO got
    FROM place_domains(codes,
        ARRAY[30, 20, 90, 100, 60, 40, 75, 35]::numeric[],
        ARRAY['Emerging','Emerging','Consistent','Consistent','Building','Emerging','Consistent','Emerging']);
    IF got <> 'gross_motor:focus:1 fine_motor:focus:2 communication:focus:3 cognitive:still_building attention_play:still_building social_emotional:strengths daily_living:strengths sensory:strengths' THEN
        RAISE EXCEPTION 'mixed: %', got;
    END IF;

    -- All tied: questionnaire order breaks the tie, every time.
    SELECT string_agg(domain_code || ':' || section, ' ' ORDER BY ord) INTO got
    FROM place_domains(ARRAY['communication','sensory','fine_motor','cognitive',
                             'gross_motor','social_emotional','daily_living','attention_play'],
        ARRAY[50,50,50,50,50,50,50,50]::numeric[],
        ARRAY['Building','Building','Building','Building','Building','Building','Building','Building']);
    IF got <> 'fine_motor:focus gross_motor:focus daily_living:focus sensory:still_building attention_play:still_building cognitive:still_building social_emotional:still_building communication:still_building' THEN
        RAISE EXCEPTION 'tied: %', got;
    END IF;

    -- Nearly all strong: focus is still the three lowest, Consistent ones too.
    SELECT string_agg(domain_code || ':' || section, ' ' ORDER BY ord) INTO got
    FROM place_domains(codes,
        ARRAY[95, 90, 85, 80, 100, 100, 100, 60]::numeric[],
        ARRAY['Consistent','Consistent','Consistent','Consistent','Consistent','Consistent','Consistent','Building']);
    IF got <> 'communication:focus sensory:focus daily_living:focus gross_motor:strengths fine_motor:strengths attention_play:strengths cognitive:strengths social_emotional:strengths' THEN
        RAISE EXCEPTION 'strong: %', got;
    END IF;

    -- More than three Emerging: the extra ones are still building.
    SELECT string_agg(domain_code || ':' || section, ' ' ORDER BY ord) INTO got
    FROM place_domains(codes,
        ARRAY[10, 20, 30, 40, 80, 80, 80, 80]::numeric[],
        ARRAY['Emerging','Emerging','Emerging','Emerging','Consistent','Consistent','Consistent','Consistent']);
    IF got <> 'fine_motor:focus gross_motor:focus daily_living:focus sensory:still_building attention_play:strengths cognitive:strengths social_emotional:strengths communication:strengths' THEN
        RAISE EXCEPTION 'emerging: %', got;
    END IF;

    RAISE NOTICE 'place_domains: all checks passed';
END;
$$;
