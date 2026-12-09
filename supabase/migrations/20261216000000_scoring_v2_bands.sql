-- FT-031: scoring v2, new band edges.
--   0-40%   Emerging   (Domains to focus on)
--   41-70%  Building   (Still building)
--   71-100% Consistent (Strengths)
-- Same rules as v1 apart from the bands. v1 is retired, never edited, so
-- check-ins already scored on it keep their results. A draft still on v1
-- restarts on v2 the next time it's opened (start_assessment, FT-023).
INSERT INTO scoring_versions (version, description, rules_json, status)
SELECT 'v2',
       'Bands 0-40 Emerging, 41-70 Building, 71-100 Consistent',
       jsonb_set(rules_json, '{bands}', '[
            {"code": "on_track", "min_percentage": 71},
            {"code": "developing", "min_percentage": 41},
            {"code": "needs_support", "min_percentage": 0}
       ]'::jsonb),
       'active'
FROM scoring_versions
WHERE version = 'v1'
ON CONFLICT (version) DO NOTHING;

UPDATE scoring_versions SET status = 'retired' WHERE version = 'v1';
