-- FT-020: Edit child profile.
--
-- One trusted call that updates the child's name, date of birth and gender
-- and the caller's own relationship to the child. Same checks as
-- create_child_profile. Only an active owner or editor may edit; anyone
-- else gets the same error as for a child that doesn't exist, so nothing
-- leaks.
--
-- Past check-ins are untouched: each assessment froze its age in months
-- and question bank version when it started (FT-019), so a new date of
-- birth only changes eligibility for check-ins started from now on.

CREATE OR REPLACE FUNCTION update_child_profile(
    p_child_id       uuid,
    p_preferred_name text,
    p_date_of_birth  date,
    p_gender         text,
    p_relationship   text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid    uuid := auth.uid();
    v_name   text := btrim(p_preferred_name);
    v_months integer;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;

    PERFORM 1
    FROM child_caregivers cc
    JOIN children c ON c.id = cc.child_id
    WHERE cc.child_id = p_child_id
      AND cc.user_id = v_uid
      AND cc.is_active
      AND cc.role IN ('owner', 'editor')
      AND c.is_active;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'child not found' USING ERRCODE = 'P0002';
    END IF;

    IF v_name IS NULL OR char_length(v_name) NOT BETWEEN 1 AND 50 THEN
        RAISE EXCEPTION 'invalid name' USING ERRCODE = '22023';
    END IF;

    v_months := child_age_months(p_date_of_birth);
    IF v_months IS NULL THEN
        RAISE EXCEPTION 'invalid date of birth' USING ERRCODE = '22023';
    END IF;
    IF NOT child_age_supported(v_months) THEN
        RAISE EXCEPTION 'unsupported age' USING ERRCODE = '22023';
    END IF;

    IF p_gender IS NOT NULL
       AND p_gender NOT IN ('girl', 'boy', 'prefer_not_to_say') THEN
        RAISE EXCEPTION 'invalid gender' USING ERRCODE = '22023';
    END IF;

    IF p_relationship IS NULL OR p_relationship NOT IN
       ('mother', 'father', 'guardian', 'grandparent', 'therapist', 'other') THEN
        RAISE EXCEPTION 'invalid relationship' USING ERRCODE = '22023';
    END IF;

    UPDATE children
    SET preferred_name = v_name,
        date_of_birth  = p_date_of_birth,
        gender         = p_gender,
        updated_at     = now()
    WHERE id = p_child_id;

    UPDATE child_caregivers
    SET relationship_type = p_relationship
    WHERE child_id = p_child_id
      AND user_id = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION update_child_profile(uuid, text, date, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION update_child_profile(uuid, text, date, text, text) TO authenticated;
