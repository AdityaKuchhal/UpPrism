-- FT-018: Create child profile.
--
-- One trusted call creates the child and the caller's owner
-- child_caregivers row together, so a child can never exist without an
-- owner. The app passes a child id it generated once per form, which makes
-- a repeated tap or a retry after a timeout return the same child instead
-- of creating a second one.
--
-- 1. Relationship chips in the app are Mother, Father, Guardian,
--    Grandparent, Therapist, Other. Keep 'parent' for older rows.
-- 2. create_child_profile(): validates everything a modified client could
--    get wrong (name, DOB, supported ages 1 to 5, gender, relationship,
--    consent) and inserts both rows in one transaction.

ALTER TABLE child_caregivers
    DROP CONSTRAINT child_caregivers_relationship_type_check;

ALTER TABLE child_caregivers
    ADD CONSTRAINT child_caregivers_relationship_type_check
    CHECK (relationship_type IN
        ('mother','father','parent','guardian','grandparent','therapist','other'));

CREATE OR REPLACE FUNCTION create_child_profile(
    p_child_id       uuid,
    p_preferred_name text,
    p_date_of_birth  date,
    p_gender         text,
    p_relationship   text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_name    text := btrim(p_preferred_name);
    v_years   int;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'not authenticated' USING ERRCODE = '42501';
    END IF;

    -- Same id again from the same caregiver: a double tap or a retry.
    IF EXISTS (
        SELECT 1 FROM child_caregivers
        WHERE child_id = p_child_id AND user_id = v_user_id
    ) THEN
        RETURN p_child_id;
    END IF;

    -- FT-017: nothing about the child is stored before consent.
    IF NOT EXISTS (
        SELECT 1 FROM user_consents
        WHERE user_id = v_user_id
          AND consent_type = 'child_data'
          AND revoked_at IS NULL
    ) THEN
        RAISE EXCEPTION 'child data consent missing' USING ERRCODE = '42501';
    END IF;

    IF v_name IS NULL OR v_name = '' OR char_length(v_name) > 50 THEN
        RAISE EXCEPTION 'invalid name' USING ERRCODE = '22023';
    END IF;

    IF p_date_of_birth IS NULL OR p_date_of_birth > current_date THEN
        RAISE EXCEPTION 'invalid date of birth' USING ERRCODE = '22023';
    END IF;

    v_years := date_part('year', age(current_date, p_date_of_birth));
    IF v_years < 1 OR v_years > 5 THEN
        RAISE EXCEPTION 'unsupported age' USING ERRCODE = '22023';
    END IF;

    IF p_gender IS NOT NULL
       AND p_gender NOT IN ('girl','boy','prefer_not_to_say') THEN
        RAISE EXCEPTION 'invalid gender' USING ERRCODE = '22023';
    END IF;

    IF p_relationship IS NULL OR p_relationship NOT IN
        ('mother','father','guardian','grandparent','therapist','other') THEN
        RAISE EXCEPTION 'invalid relationship' USING ERRCODE = '22023';
    END IF;

    INSERT INTO children (id, preferred_name, date_of_birth, gender)
    VALUES (p_child_id, v_name, p_date_of_birth, p_gender);

    INSERT INTO child_caregivers (child_id, user_id, relationship_type, role)
    VALUES (p_child_id, v_user_id, p_relationship, 'owner');

    RETURN p_child_id;
END;
$$;

REVOKE ALL ON FUNCTION create_child_profile(uuid, text, date, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION create_child_profile(uuid, text, date, text, text) TO authenticated;
