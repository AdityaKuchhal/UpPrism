-- FT-019: Age & assessment eligibility.
--
-- Age is never stored on the child. It is worked out from date_of_birth
-- on the server's date whenever it's needed, and frozen once on the
-- assessment when a check-in starts, so a birthday mid-check-in can't
-- change which questions that check-in uses.
--
-- 1. child_age_months(): whole months between DOB and a date. A month
--    counts once its day comes round (DOB 14 Mar -> 1 month on 14 Apr).
-- 2. child_assessment_eligibility(): age in months, whether the child is
--    in the supported range (12 to 71 months, ages 1 to 5) and the active
--    question bank version. Only the child's caregivers may ask.
-- 3. assessments.child_age_months: set by the server on insert. It and the
--    question bank version never change afterwards, in progress or not.
--    Insert is refused for an unsupported age, and the question bank
--    version defaults to the active one.

CREATE OR REPLACE FUNCTION child_age_months(p_dob date, p_on date DEFAULT current_date)
RETURNS integer
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT CASE
        WHEN p_dob IS NULL OR p_on IS NULL OR p_dob > p_on THEN NULL
        ELSE (date_part('year', age(p_on, p_dob)) * 12
              + date_part('month', age(p_on, p_dob)))::integer
    END;
$$;

CREATE OR REPLACE FUNCTION child_age_supported(p_age_months integer)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT p_age_months IS NOT NULL AND p_age_months BETWEEN 12 AND 71;
$$;

CREATE OR REPLACE FUNCTION active_question_bank_version_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT id FROM question_bank_versions
    WHERE status = 'active'
    ORDER BY published_at DESC NULLS LAST, created_at DESC
    LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION child_assessment_eligibility(p_child_id uuid)
RETURNS TABLE (
    age_months               integer,
    supported                boolean,
    question_bank_version_id uuid
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_dob    date;
    v_months integer;
BEGIN
    IF NOT is_active_child_caregiver(p_child_id) THEN
        RAISE EXCEPTION 'not a caregiver of this child' USING ERRCODE = '42501';
    END IF;

    SELECT date_of_birth INTO v_dob FROM children
    WHERE id = p_child_id AND is_active;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'child not found' USING ERRCODE = 'P0002';
    END IF;

    v_months := child_age_months(v_dob);
    age_months := v_months;
    supported := child_age_supported(v_months);
    question_bank_version_id :=
        CASE WHEN supported THEN active_question_bank_version_id() END;
    RETURN NEXT;
END;
$$;

REVOKE ALL ON FUNCTION child_assessment_eligibility(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION child_assessment_eligibility(uuid) TO authenticated;
REVOKE ALL ON FUNCTION active_question_bank_version_id() FROM PUBLIC;

ALTER TABLE assessments ADD COLUMN child_age_months smallint;

CREATE OR REPLACE FUNCTION set_assessment_child_age()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_months integer;
BEGIN
    IF TG_OP = 'INSERT' THEN
        SELECT child_age_months(date_of_birth) INTO v_months
        FROM children WHERE id = NEW.child_id;

        IF NOT child_age_supported(v_months) THEN
            RAISE EXCEPTION 'child age % months is outside the supported range', v_months
                USING ERRCODE = '22023';
        END IF;

        NEW.child_age_months := v_months;
        IF NEW.question_bank_version_id IS NULL THEN
            NEW.question_bank_version_id := active_question_bank_version_id();
        END IF;
    ELSIF NEW.child_age_months IS DISTINCT FROM OLD.child_age_months
       OR NEW.question_bank_version_id IS DISTINCT FROM OLD.question_bank_version_id THEN
        RAISE EXCEPTION 'assessment age and question bank version are set at start and cannot change (assessment %)',
            OLD.id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_assessments_child_age
    BEFORE INSERT OR UPDATE ON assessments
    FOR EACH ROW
    EXECUTE FUNCTION set_assessment_child_age();
