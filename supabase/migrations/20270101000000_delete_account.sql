-- FT-055: delete the signed-in parent's account.
--
-- Retention (Security and Access 7.1): the account, profile and every
-- child they own are deleted, with all of each child's data. Consent records
-- are kept as proof of consent but lose both the parent and child links.
-- Audit logs are kept with the parent's identifiers removed. A fresh sign-in
-- (within 10 minutes, from the token's amr) is required first.
--
-- The child erase moves out of delete_child into erase_child_data so both
-- use the same steps. Only these functions can call it.

CREATE OR REPLACE FUNCTION erase_child_data(p_child_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_counts jsonb;
BEGIN
    PERFORM 1 FROM children WHERE id = p_child_id FOR UPDATE;

    SELECT jsonb_build_object(
        'assessments', (SELECT count(*) FROM assessments WHERE child_id = p_child_id),
        'activity_sessions', (SELECT count(*) FROM activity_sessions WHERE child_id = p_child_id),
        'recommendations', (SELECT count(*) FROM activity_recommendations WHERE child_id = p_child_id),
        'ai_runs', (SELECT count(*) FROM ai_analysis_runs WHERE child_id = p_child_id),
        'caregivers', (SELECT count(*) FROM child_caregivers WHERE child_id = p_child_id)
    ) INTO v_counts;

    PERFORM set_config('upprism.erasing_child', p_child_id::text, true);

    DELETE FROM activity_sessions WHERE child_id = p_child_id;  -- feedback cascades
    DELETE FROM activity_recommendations WHERE child_id = p_child_id;
    DELETE FROM ai_analysis_runs WHERE child_id = p_child_id;
    DELETE FROM domain_results
    WHERE assessment_id IN (SELECT id FROM assessments WHERE child_id = p_child_id);
    DELETE FROM assessment_responses
    WHERE assessment_id IN (SELECT id FROM assessments WHERE child_id = p_child_id);
    DELETE FROM child_priorities WHERE child_id = p_child_id;
    DELETE FROM assessments WHERE child_id = p_child_id;
    UPDATE user_consents SET child_id = NULL WHERE child_id = p_child_id;
    DELETE FROM child_caregivers WHERE child_id = p_child_id;
    DELETE FROM children WHERE id = p_child_id;

    PERFORM set_config('upprism.erasing_child', '', true);
    RETURN v_counts;
END;
$$;

REVOKE ALL ON FUNCTION erase_child_data(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION erase_child_data(uuid) FROM authenticated, anon;

CREATE OR REPLACE FUNCTION delete_child(p_child_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_counts jsonb;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM child_caregivers cc
        WHERE cc.child_id = p_child_id AND cc.user_id = v_uid
          AND cc.is_active AND cc.role = 'owner'
    ) THEN
        RAISE EXCEPTION 'only the child''s owner can delete this profile'
            USING ERRCODE = '42501';
    END IF;

    v_counts := erase_child_data(p_child_id);

    INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
    VALUES (v_uid, 'child.deleted', 'child', p_child_id, v_counts);
END;
$$;

-- Consent records outlive the account, without the parent's id.
ALTER TABLE user_consents ALTER COLUMN user_id DROP NOT NULL;
ALTER TABLE user_consents DROP CONSTRAINT IF EXISTS user_consents_user_id_fkey;
ALTER TABLE user_consents ADD CONSTRAINT user_consents_user_id_fkey
    FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL;

CREATE OR REPLACE FUNCTION delete_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_signed_in bigint;
    v_child uuid;
    v_children int := 0;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;

    -- The newest real sign-in on this token, not a refresh.
    SELECT max((e->>'timestamp')::bigint) INTO v_signed_in
    FROM jsonb_array_elements(COALESCE(auth.jwt()->'amr', '[]'::jsonb)) e;
    IF v_signed_in IS NULL OR to_timestamp(v_signed_in) < now() - interval '10 minutes' THEN
        RAISE EXCEPTION 'sign in again to delete the account' USING ERRCODE = '28000';
    END IF;

    FOR v_child IN
        SELECT cc.child_id FROM child_caregivers cc
        WHERE cc.user_id = v_uid AND cc.role = 'owner'
    LOOP
        PERFORM erase_child_data(v_child);
        v_children := v_children + 1;
    END LOOP;
    DELETE FROM child_caregivers WHERE user_id = v_uid;

    -- Nothing should be left that names this parent in another family's
    -- records (there are no shared children yet). Stop rather than guess.
    IF EXISTS (SELECT 1 FROM assessments WHERE started_by_user_id = v_uid)
       OR EXISTS (SELECT 1 FROM assessment_responses WHERE answered_by_user_id = v_uid)
       OR EXISTS (SELECT 1 FROM activity_sessions WHERE performed_by_user_id = v_uid) THEN
        RAISE EXCEPTION 'this account has records in a child it does not own'
            USING ERRCODE = '55000';
    END IF;

    DELETE FROM profiles WHERE user_id = v_uid;
    UPDATE audit_logs SET entity_id = NULL WHERE entity_id = v_uid;
    INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
    VALUES (NULL, 'account.deleted', 'user', NULL,
            jsonb_build_object('children', v_children));

    -- Sessions, identities and tokens go with it; audit actors and consent
    -- owners are set to NULL by their foreign keys.
    DELETE FROM auth.users WHERE id = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION delete_account() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION delete_account() TO authenticated;
