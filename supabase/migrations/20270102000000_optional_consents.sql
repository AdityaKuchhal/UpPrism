-- FT-056: optional consents the parent can turn on and off.
--
-- 1. A consent type for anonymous product analytics (off until opted in).
-- 2. set_optional_consent turns 'ai_processing' or 'analytics' on (a new
--    row for the current document version) or off (revoked_at on the
--    active rows). Rows are never deleted, so the history stays. Required
--    consents can't be revoked here; deleting the account is the way out.

ALTER TABLE user_consents
    DROP CONSTRAINT user_consents_consent_type_check;

ALTER TABLE user_consents
    ADD CONSTRAINT user_consents_consent_type_check
    CHECK (consent_type IN ('product_notice','terms','privacy','child_data',
                            'ai_processing','analytics'));

CREATE OR REPLACE FUNCTION set_optional_consent(
    p_type text,
    p_document_version text,
    p_on boolean
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
    END IF;
    IF p_type NOT IN ('ai_processing', 'analytics') THEN
        RAISE EXCEPTION 'only optional consents can be changed here'
            USING ERRCODE = '22023';
    END IF;
    IF p_document_version IS NULL OR length(trim(p_document_version)) = 0 THEN
        RAISE EXCEPTION 'document version is required' USING ERRCODE = '22023';
    END IF;

    IF p_on THEN
        IF NOT EXISTS (
            SELECT 1 FROM user_consents
            WHERE user_id = v_uid AND consent_type = p_type
              AND document_version = p_document_version AND revoked_at IS NULL
        ) THEN
            INSERT INTO user_consents (user_id, consent_type, document_version)
            VALUES (v_uid, p_type, p_document_version);
        END IF;
    ELSE
        UPDATE user_consents SET revoked_at = now()
        WHERE user_id = v_uid AND consent_type = p_type AND revoked_at IS NULL;
    END IF;

    INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
    VALUES (v_uid, CASE WHEN p_on THEN 'consent.granted' ELSE 'consent.revoked' END,
            'user', v_uid,
            jsonb_build_object('consent_type', p_type, 'document_version', p_document_version));
END;
$$;

REVOKE ALL ON FUNCTION set_optional_consent(text, text, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION set_optional_consent(text, text, boolean) TO authenticated;
