-- FT-035: the activity library's rules and publishing.
--
-- An activity is one version of a piece of content. activity_key stays the
-- same across versions; version counts up from 1. Parents read published
-- versions only (activities_select_published, FT-005) and can't write any.
--
-- Rules every version meets, draft or not:
--   key           lowercase words joined by underscores
--   text          title, target skill and why it helps aren't blank; safety
--                 notes are either missing or not blank
--   age window    0 to 216 months, min no more than max
--   duration      1 to 120 minutes
--   materials     a JSON list of non-blank strings, in order (may be empty)
--   steps         a JSON list of at least one non-blank string, in order
--
-- Once published, a version doesn't change: a past recommendation keeps
-- meaning what it meant. The only change left is published -> retired. To
-- edit, add the next version as a draft and publish it with publish_activity,
-- which retires the old one. Only one version per key is published at a time.
-- Published and retired versions can't be deleted.

CREATE OR REPLACE FUNCTION activity_text_list_ok(p_list jsonb, p_min integer)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT jsonb_typeof(p_list) = 'array'
       AND jsonb_array_length(p_list) >= p_min
       AND NOT EXISTS (
           SELECT 1 FROM jsonb_array_elements(p_list) e
           WHERE jsonb_typeof(e) <> 'string' OR btrim(e #>> '{}') = ''
       );
$$;

ALTER TABLE activities
    ADD CONSTRAINT activities_key_format CHECK (activity_key ~ '^[a-z0-9]+(_[a-z0-9]+)*$'),
    ADD CONSTRAINT activities_version_positive CHECK (version >= 1),
    ADD CONSTRAINT activities_text_present CHECK (
        btrim(title) <> '' AND btrim(target_skill) <> '' AND btrim(benefits) <> ''
        AND (safety_notes IS NULL OR btrim(safety_notes) <> '')
    ),
    ADD CONSTRAINT activities_age_range CHECK (age_min_months >= 0 AND age_max_months <= 216),
    ADD CONSTRAINT activities_duration_range CHECK (duration_minutes BETWEEN 1 AND 120),
    ADD CONSTRAINT activities_materials_list CHECK (activity_text_list_ok(materials, 0)),
    ADD CONSTRAINT activities_steps_list CHECK (activity_text_list_ok(steps, 1));

CREATE UNIQUE INDEX activities_one_published_per_key
    ON activities (activity_key) WHERE status = 'published';

CREATE OR REPLACE FUNCTION activities_lock_published()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.status <> 'draft' THEN
            RAISE EXCEPTION 'published activities can''t be deleted; retire them'
                USING ERRCODE = '55000';
        END IF;
        RETURN OLD;
    END IF;

    IF OLD.status = 'retired' THEN
        RAISE EXCEPTION 'retired activities don''t change; add a new version'
            USING ERRCODE = '55000';
    END IF;
    IF OLD.status = 'published' AND (
        NEW.status <> 'retired'
        OR to_jsonb(NEW) - 'status' <> to_jsonb(OLD) - 'status'
    ) THEN
        RAISE EXCEPTION 'published activities don''t change; add a new version'
            USING ERRCODE = '55000';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER activities_lock_published
    BEFORE UPDATE OR DELETE ON activities
    FOR EACH ROW EXECUTE FUNCTION activities_lock_published();

-- Content is managed from the backend only.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON activities FROM anon, authenticated;

-- Publish a draft version and retire whatever version of that key was
-- published before. Publishing the version that's already published returns
-- it unchanged. Backend (service role) only.
CREATE OR REPLACE FUNCTION publish_activity(p_key text, p_version integer)
RETURNS uuid
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
    v_row activities%ROWTYPE;
BEGIN
    PERFORM pg_advisory_xact_lock(hashtext('publish_activity:' || p_key));

    SELECT * INTO v_row FROM activities a
    WHERE a.activity_key = p_key AND a.version = p_version
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'no activity % version %', p_key, p_version USING ERRCODE = 'P0002';
    END IF;
    IF v_row.status = 'published' THEN
        RETURN v_row.id;
    END IF;
    IF v_row.status <> 'draft' THEN
        RAISE EXCEPTION 'only a draft can be published' USING ERRCODE = '55000';
    END IF;

    UPDATE activities SET status = 'retired'
    WHERE activity_key = p_key AND status = 'published';
    UPDATE activities SET status = 'published' WHERE id = v_row.id;
    RETURN v_row.id;
END;
$$;

REVOKE ALL ON FUNCTION publish_activity(text, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION publish_activity(text, integer) TO service_role;
