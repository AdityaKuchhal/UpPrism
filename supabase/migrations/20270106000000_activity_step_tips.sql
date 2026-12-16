-- SCRUM-125: a plain explanation for the parent under each guided step
-- (how to do it, what to watch for, why it helps). Written once per
-- activity, not per child. Null until an activity has them; when set,
-- there's exactly one entry per step, in the same order.

ALTER TABLE activities
    ADD COLUMN step_tips jsonb
    CONSTRAINT activities_step_tips_shape CHECK (
        step_tips IS NULL
        OR (jsonb_typeof(step_tips) = 'array'
            AND jsonb_array_length(step_tips) = jsonb_array_length(steps))
    );
