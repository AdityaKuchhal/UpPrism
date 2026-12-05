-- FT-017: Product notice & consent.
--
-- 1. A consent type for the "Support, not a diagnosis" acknowledgement.
-- 2. Parents can record their own acceptances from the app. Rows are
--    append-only from the client (no UPDATE/DELETE policy), so a new
--    document_version adds rows and never rewrites earlier ones.
--    Revoking (revoked_at) is left to FT-056.

ALTER TABLE user_consents
    DROP CONSTRAINT user_consents_consent_type_check;

ALTER TABLE user_consents
    ADD CONSTRAINT user_consents_consent_type_check
    CHECK (consent_type IN ('product_notice','terms','privacy','child_data','ai_processing'));

CREATE POLICY user_consents_insert_own
    ON user_consents FOR INSERT TO authenticated
    WITH CHECK (
        user_id = auth.uid()
        AND revoked_at IS NULL
        AND (child_id IS NULL OR is_active_child_caregiver(child_id))
    );
