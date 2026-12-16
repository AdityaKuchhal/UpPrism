-- SCRUM-123: save token counts from the provider on each AI run, so the
-- real cost of summaries can be read from the table. Nullable: older rows
-- and runs that failed before a response have none.

ALTER TABLE ai_analysis_runs
    ADD COLUMN input_tokens  integer CHECK (input_tokens >= 0),
    ADD COLUMN output_tokens integer CHECK (output_tokens >= 0);
