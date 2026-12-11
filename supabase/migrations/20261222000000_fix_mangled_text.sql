-- SCRUM-117: the activity seed and question bank were pasted with their
-- UTF-8 dashes read as Mac Roman, so "—" is stored as "‚Äî". Put the real
-- characters back in place. Rows keep their ids, keys and versions, so plans,
-- completions and assessments still point at the same activities and
-- questions. The published-content locks are paused only for this repair.

BEGIN;

CREATE FUNCTION pg_temp.unmangle(t text) RETURNS text
LANGUAGE sql IMMUTABLE AS $$
    SELECT replace(replace(replace(replace(replace(replace(replace(replace(t,
        '‚Äî', '—'), '‚Äì', '–'),
        '‚Äò', '‘'), '‚Äô', '’'),
        '‚Äú', '“'), '‚Äù', '”'),
        '‚Ä¶', '…'), '‚Ä¢', '•');
$$;

ALTER TABLE activities DISABLE TRIGGER activities_lock_published;

UPDATE activities SET
    title          = pg_temp.unmangle(title),
    target_skill   = pg_temp.unmangle(target_skill),
    benefits       = pg_temp.unmangle(benefits),
    safety_notes   = pg_temp.unmangle(safety_notes),
    evidence_notes = pg_temp.unmangle(evidence_notes),
    materials      = pg_temp.unmangle(materials::text)::jsonb,
    steps          = pg_temp.unmangle(steps::text)::jsonb
WHERE concat_ws(' ', title, target_skill, benefits, safety_notes,
                evidence_notes, materials::text, steps::text) LIKE '%‚Ä%';

ALTER TABLE activities ENABLE TRIGGER activities_lock_published;

ALTER TABLE questions DISABLE TRIGGER trg_questions_locked;

UPDATE questions SET
    prompt      = pg_temp.unmangle(prompt),
    helper_text = pg_temp.unmangle(helper_text)
WHERE concat_ws(' ', prompt, helper_text) LIKE '%‚Ä%';

ALTER TABLE questions ENABLE TRIGGER trg_questions_locked;

-- Nothing mangled may remain; otherwise the whole repair rolls back.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM activities
        WHERE concat_ws(' ', title, target_skill, benefits, safety_notes,
                        evidence_notes, materials::text, steps::text) LIKE '%‚Ä%'
    ) OR EXISTS (
        SELECT 1 FROM questions
        WHERE concat_ws(' ', prompt, helper_text) LIKE '%‚Ä%'
    ) THEN
        RAISE EXCEPTION 'mangled text still present';
    END IF;
END;
$$;

COMMIT;
