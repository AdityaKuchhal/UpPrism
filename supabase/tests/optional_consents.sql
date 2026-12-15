-- FT-056: set_optional_consent and consent privacy for a throwaway parent
-- made here, rolled back. Run after the migration. Raises on the first
-- failure; otherwise ends with "Success. No rows returned".
BEGIN;

DO $$
DECLARE
    v_uid   uuid := gen_random_uuid();
    v_other uuid := gen_random_uuid();
    v_n     int;
BEGIN
    INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data,
                            created_at, updated_at)
    VALUES (v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated',
            'authenticated', 'consenttest-' || v_uid || '@example.com',
            '{"full_name":"Consent Test"}', now(), now()),
           (v_other, '00000000-0000-0000-0000-000000000000', 'authenticated',
            'authenticated', 'consenttest-' || v_other || '@example.com',
            '{"full_name":"Other Test"}', now(), now());
    INSERT INTO user_consents (user_id, consent_type, document_version)
    VALUES (v_uid, 'privacy', 'v1'), (v_other, 'privacy', 'v1');

    PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_uid, 'role', 'authenticated')::text, true);

    -- On twice: one active row.
    PERFORM set_optional_consent('analytics', 'v1', true);
    PERFORM set_optional_consent('analytics', 'v1', true);
    SELECT count(*) INTO v_n FROM user_consents
    WHERE user_id = v_uid AND consent_type = 'analytics' AND revoked_at IS NULL;
    IF v_n <> 1 THEN RAISE EXCEPTION 'FAIL: % active analytics rows', v_n; END IF;

    -- Off keeps the row, revoked.
    PERFORM set_optional_consent('analytics', 'v1', false);
    SELECT count(*) INTO v_n FROM user_consents
    WHERE user_id = v_uid AND consent_type = 'analytics' AND revoked_at IS NOT NULL;
    IF v_n <> 1 THEN RAISE EXCEPTION 'FAIL: revoking lost the history'; END IF;

    -- On again: a new row, the old one stays revoked.
    PERFORM set_optional_consent('analytics', 'v1', true);
    SELECT count(*) INTO v_n FROM user_consents WHERE user_id = v_uid AND consent_type = 'analytics';
    IF v_n <> 2 THEN RAISE EXCEPTION 'FAIL: expected 2 analytics rows, got %', v_n; END IF;

    -- Required consents can't be revoked here.
    BEGIN
        PERFORM set_optional_consent('privacy', 'v1', false);
        RAISE EXCEPTION 'FAIL: a required consent was revoked';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    IF EXISTS (SELECT 1 FROM user_consents WHERE user_id = v_uid
               AND consent_type = 'privacy' AND revoked_at IS NOT NULL) THEN
        RAISE EXCEPTION 'FAIL: privacy consent changed';
    END IF;

    -- It never touches another parent's rows.
    IF EXISTS (SELECT 1 FROM user_consents WHERE user_id = v_other
               AND (consent_type = 'analytics' OR revoked_at IS NOT NULL)) THEN
        RAISE EXCEPTION 'FAIL: another parent''s consents changed';
    END IF;

    -- Audited.
    SELECT count(*) INTO v_n FROM audit_logs
    WHERE actor_user_id = v_uid AND action IN ('consent.granted', 'consent.revoked');
    IF v_n <> 4 THEN RAISE EXCEPTION 'FAIL: expected 4 audit entries, got %', v_n; END IF;

    -- Signed out: refused.
    PERFORM set_config('request.jwt.claims', '{}', true);
    BEGIN
        PERFORM set_optional_consent('analytics', 'v1', true);
        RAISE EXCEPTION 'FAIL: changed consent without a user';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END;
$$;

-- Another parent can't read this parent's consent history (RLS, as the
-- authenticated role).
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'user_consents' AND cmd IN ('UPDATE', 'DELETE', 'ALL')
    ) THEN
        RAISE EXCEPTION 'FAIL: user_consents allows direct updates or deletes';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'user_consents' AND cmd = 'SELECT'
          AND qual ILIKE '%auth.uid()%'
    ) THEN
        RAISE EXCEPTION 'FAIL: user_consents reads are not limited to the owner';
    END IF;
END;
$$;

ROLLBACK;
