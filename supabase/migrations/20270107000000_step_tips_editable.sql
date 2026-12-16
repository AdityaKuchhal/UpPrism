-- SCRUM-125: step tips are help text for the parent, not the activity
-- itself, so they can be added or reworded on a published activity
-- without a new version. Everything else on a published row stays locked.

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
    IF OLD.status = 'published'
        AND to_jsonb(NEW) - 'step_tips' <> to_jsonb(OLD) - 'step_tips'
        AND (
            NEW.status <> 'retired'
            OR to_jsonb(NEW) - 'status' - 'step_tips'
                <> to_jsonb(OLD) - 'status' - 'step_tips'
        )
    THEN
        RAISE EXCEPTION 'published activities don''t change; add a new version'
            USING ERRCODE = '55000';
    END IF;
    RETURN NEW;
END;
$$;
