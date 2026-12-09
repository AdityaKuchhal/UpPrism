-- FT-022: Versioned question bank and eligible-question query.
--
-- 1. Bank v1, seeded from the questions the app has shipped on-device so
--    far (lib/features/assessment/data/question_bank.dart): four age bands
--    (12-23, 24-35, 36-47 and 48-71 months), 8 domains, 5 slots each, plus
--    communication fallback steps. Fallback steps share their slot and
--    don't count toward the 40.
-- 2. Fallbacks are checked as they are written: same bank version, same
--    slot, and the target is exactly one level simpler. Levels only go
--    up, so a cycle can't be stored.
-- 3. Once a submitted assessment uses a bank version, its questions and
--    fallbacks can't be added to, changed or removed.
-- 4. assessment_questions(child_id, assessment_id): the eligible questions
--    in domain and slot order, with answer options and fallback links.
--    Without an assessment it uses today's age and the active version;
--    with one, the age and version frozen on that assessment (FT-019).

ALTER TABLE questions
    ADD CONSTRAINT questions_version_key_unique
        UNIQUE (bank_version_id, question_key),
    ADD CONSTRAINT questions_version_slot_level_unique
        UNIQUE (bank_version_id, slot_key, fallback_level, age_min_months);

ALTER TABLE question_fallbacks
    ADD CONSTRAINT question_fallbacks_trigger_score_check
        CHECK (trigger_score IN (0, 1, 2)),
    ADD CONSTRAINT question_fallbacks_rule_unique
        UNIQUE (question_id, trigger_score, priority);

-- ── Locked once used ─────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION question_bank_version_locked(p_version_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM assessments
        WHERE question_bank_version_id = p_version_id
          AND submitted_at IS NOT NULL
    );
$$;

CREATE OR REPLACE FUNCTION prevent_locked_question_change()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF (TG_OP <> 'INSERT' AND question_bank_version_locked(OLD.bank_version_id))
       OR (TG_OP <> 'DELETE' AND question_bank_version_locked(NEW.bank_version_id)) THEN
        RAISE EXCEPTION 'question bank version is used by a submitted assessment and cannot change';
    END IF;
    RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE TRIGGER trg_questions_locked
    BEFORE INSERT OR UPDATE OR DELETE ON questions
    FOR EACH ROW EXECUTE FUNCTION prevent_locked_question_change();

-- ── Fallback rules ───────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION check_question_fallback()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_from questions%ROWTYPE;
    v_to   questions%ROWTYPE;
BEGIN
    IF TG_OP <> 'INSERT' THEN
        SELECT * INTO v_from FROM questions WHERE id = OLD.question_id;
        IF question_bank_version_locked(v_from.bank_version_id) THEN
            RAISE EXCEPTION 'question bank version is used by a submitted assessment and cannot change';
        END IF;
    END IF;
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    SELECT * INTO v_from FROM questions WHERE id = NEW.question_id;
    SELECT * INTO v_to FROM questions WHERE id = NEW.fallback_question_id;

    IF question_bank_version_locked(v_from.bank_version_id) THEN
        RAISE EXCEPTION 'question bank version is used by a submitted assessment and cannot change';
    END IF;
    IF v_from.bank_version_id IS DISTINCT FROM v_to.bank_version_id
       OR v_from.slot_key IS DISTINCT FROM v_to.slot_key
       OR v_from.age_min_months IS DISTINCT FROM v_to.age_min_months
       OR v_to.fallback_level IS DISTINCT FROM v_from.fallback_level + 1 THEN
        RAISE EXCEPTION 'fallback must point to the next simpler step in the same slot and version (% -> %)',
            v_from.question_key, v_to.question_key
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_question_fallbacks_check
    BEFORE INSERT OR UPDATE OR DELETE ON question_fallbacks
    FOR EACH ROW EXECUTE FUNCTION check_question_fallback();

-- ── Bank v1 ──────────────────────────────────────────────────────────────
INSERT INTO question_bank_versions (version, description, status, published_at)
VALUES ('v1', 'Launch bank: 8 domains x 5 slots per age band, communication fallbacks',
        'active', now());

INSERT INTO questions (bank_version_id, question_key, domain_code, prompt, age_min_months, age_max_months, slot_key, fallback_level, sort_order)
SELECT v.id, s.* FROM question_bank_versions v, (VALUES
    ('ap12_1', 'attention_play', 'Focuses on a single toy for 30 seconds', 12, 23, 'attention_play.12.1', 0, 1),
    ('ap12_2', 'attention_play', 'Explores toys by touching or mouthing', 12, 23, 'attention_play.12.2', 0, 2),
    ('ap12_3', 'attention_play', 'Maintains eye contact briefly during play', 12, 23, 'attention_play.12.3', 0, 3),
    ('ap12_4', 'attention_play', 'Comfortable with turn taking', 12, 23, 'attention_play.12.4', 0, 4),
    ('ap12_5', 'attention_play', 'Responds to their name during play', 12, 23, 'attention_play.12.5', 0, 5),
    ('cog12_1', 'cognitive', 'Recognizes familiar people', 12, 23, 'cognitive.12.1', 0, 1),
    ('cog12_2', 'cognitive', 'Looks for a hidden toy', 12, 23, 'cognitive.12.2', 0, 2),
    ('cog12_3', 'cognitive', 'Matches simple objects (pictures, shapes)', 12, 23, 'cognitive.12.3', 0, 3),
    ('cog12_4', 'cognitive', 'Recognizes favourite toys', 12, 23, 'cognitive.12.4', 0, 4),
    ('cog12_5', 'cognitive', 'Imitates a simple action', 12, 23, 'cognitive.12.5', 0, 5),
    ('dl12_1', 'daily_living', 'Holds a bottle or sippy cup', 12, 23, 'daily_living.12.1', 0, 1),
    ('dl12_2', 'daily_living', 'Helps push arm through sleeve', 12, 23, 'daily_living.12.2', 0, 2),
    ('dl12_3', 'daily_living', 'Tries brushing teeth or washing hands with help', 12, 23, 'daily_living.12.3', 0, 3),
    ('dl12_4', 'daily_living', 'Sits on potty with support', 12, 23, 'daily_living.12.4', 0, 4),
    ('dl12_5', 'daily_living', 'Gets upset with changes to their routine', 12, 23, 'daily_living.12.5', 0, 5),
    ('fm12_1', 'fine_motor', 'Holds toys with both hands', 12, 23, 'fine_motor.12.1', 0, 1),
    ('fm12_2', 'fine_motor', 'Stacks 2–3 blocks', 12, 23, 'fine_motor.12.2', 0, 2),
    ('fm12_3', 'fine_motor', 'Turns pages of a book', 12, 23, 'fine_motor.12.3', 0, 3),
    ('fm12_4', 'fine_motor', 'Puts objects into a container', 12, 23, 'fine_motor.12.4', 0, 4),
    ('fm12_5', 'fine_motor', 'Scribbles with a crayon', 12, 23, 'fine_motor.12.5', 0, 5),
    ('gm12_1', 'gross_motor', 'Stands without support', 12, 23, 'gross_motor.12.1', 0, 1),
    ('gm12_2', 'gross_motor', 'Walks independently', 12, 23, 'gross_motor.12.2', 0, 2),
    ('gm12_3', 'gross_motor', 'Pushes toys while walking', 12, 23, 'gross_motor.12.3', 0, 3),
    ('gm12_4', 'gross_motor', 'Throws a ball forward', 12, 23, 'gross_motor.12.4', 0, 4),
    ('gm12_5', 'gross_motor', 'Climbs onto furniture', 12, 23, 'gross_motor.12.5', 0, 5),
    ('sen12_1', 'sensory', 'Comfortable with loud music', 12, 23, 'sensory.12.1', 0, 1),
    ('sen12_2', 'sensory', 'Comfortable with different textures', 12, 23, 'sensory.12.2', 0, 2),
    ('sen12_3', 'sensory', 'Comfortable in crowded places', 12, 23, 'sensory.12.3', 0, 3),
    ('sen12_4', 'sensory', 'Comfortable with bright light', 12, 23, 'sensory.12.4', 0, 4),
    ('sen12_5', 'sensory', 'Comfortable playing with water', 12, 23, 'sensory.12.5', 0, 5),
    ('se12_1', 'social_emotional', 'Smiles at familiar people', 12, 23, 'social_emotional.12.1', 0, 1),
    ('se12_2', 'social_emotional', 'Enjoys playing with parent', 12, 23, 'social_emotional.12.2', 0, 2),
    ('se12_3', 'social_emotional', 'Shows toys to adults', 12, 23, 'social_emotional.12.3', 0, 3),
    ('se12_4', 'social_emotional', 'Expresses or understands a range of emotions', 12, 23, 'social_emotional.12.4', 0, 4),
    ('se12_5', 'social_emotional', 'Likes hugs, cuddles or pressure on body', 12, 23, 'social_emotional.12.5', 0, 5),
    ('ap23_1', 'attention_play', 'Responds to "show me" or "where is" during play', 24, 35, 'attention_play.23.1', 0, 1),
    ('ap23_2', 'attention_play', 'Shifts attention from one toy to another without meltdown', 24, 35, 'attention_play.23.2', 0, 2),
    ('ap23_3', 'attention_play', 'Repeats simple play actions (e.g., feed a doll)', 24, 35, 'attention_play.23.3', 0, 3),
    ('ap23_4', 'attention_play', 'Stays focused on one task for more than a few minutes', 24, 35, 'attention_play.23.4', 0, 4),
    ('ap23_5', 'attention_play', 'Sits for a short structured activity (2–3 min) with an adult', 24, 35, 'attention_play.23.5', 0, 5),
    ('cog23_1', 'cognitive', 'Recognizes colours and shapes', 24, 35, 'cognitive.23.1', 0, 1),
    ('cog23_2', 'cognitive', 'Sorts objects by colour or shape', 24, 35, 'cognitive.23.2', 0, 2),
    ('cog23_3', 'cognitive', 'Completes a simple puzzle', 24, 35, 'cognitive.23.3', 0, 3),
    ('cog23_4', 'cognitive', 'Identifies body parts', 24, 35, 'cognitive.23.4', 0, 4),
    ('cog23_5', 'cognitive', 'Recognizes common objects or personal belongings', 24, 35, 'cognitive.23.5', 0, 5),
    ('dl23_1', 'daily_living', 'Drinks from an open cup', 24, 35, 'daily_living.23.1', 0, 1),
    ('dl23_2', 'daily_living', 'Uses a spoon with little spilling', 24, 35, 'daily_living.23.2', 0, 2),
    ('dl23_3', 'daily_living', 'Removes simple clothing', 24, 35, 'daily_living.23.3', 0, 3),
    ('dl23_4', 'daily_living', 'Tries brushing teeth or washing hands with help', 24, 35, 'daily_living.23.4', 0, 4),
    ('dl23_5', 'daily_living', 'Indicates need to use the toilet', 24, 35, 'daily_living.23.5', 0, 5),
    ('fm23_1', 'fine_motor', 'Stacks 5–6 blocks', 24, 35, 'fine_motor.23.1', 0, 1),
    ('fm23_2', 'fine_motor', 'Draws simple lines', 24, 35, 'fine_motor.23.2', 0, 2),
    ('fm23_3', 'fine_motor', 'Snips paper with child scissors (with adult help)', 24, 35, 'fine_motor.23.3', 0, 3),
    ('fm23_4', 'fine_motor', 'Uses pincer grasp to pick up small objects', 24, 35, 'fine_motor.23.4', 0, 4),
    ('fm23_5', 'fine_motor', 'Pulls off socks or loose shoes', 24, 35, 'fine_motor.23.5', 0, 5),
    ('gm23_1', 'gross_motor', 'Runs a short distance', 24, 35, 'gross_motor.23.1', 0, 1),
    ('gm23_2', 'gross_motor', 'Kicks a ball', 24, 35, 'gross_motor.23.2', 0, 2),
    ('gm23_3', 'gross_motor', 'Jumps with both feet', 24, 35, 'gross_motor.23.3', 0, 3),
    ('gm23_4', 'gross_motor', 'Walks up stairs with support', 24, 35, 'gross_motor.23.4', 0, 4),
    ('gm23_5', 'gross_motor', 'Throws a ball overhand with some aim', 24, 35, 'gross_motor.23.5', 0, 5),
    ('sen23_1', 'sensory', 'Comfortable with loud noise (vacuum, blender)', 24, 35, 'sensory.23.1', 0, 1),
    ('sen23_2', 'sensory', 'Comfortable with different textures (sand, grass)', 24, 35, 'sensory.23.2', 0, 2),
    ('sen23_3', 'sensory', 'Comfortable in crowded places', 24, 35, 'sensory.23.3', 0, 3),
    ('sen23_4', 'sensory', 'Comfortable with bright light', 24, 35, 'sensory.23.4', 0, 4),
    ('sen23_5', 'sensory', 'Comfortable playing with water', 24, 35, 'sensory.23.5', 0, 5),
    ('se23_1', 'social_emotional', 'Plays alongside other children (parallel play)', 24, 35, 'social_emotional.23.1', 0, 1),
    ('se23_2', 'social_emotional', 'Shows excitement when seeing familiar peers', 24, 35, 'social_emotional.23.2', 0, 2),
    ('se23_3', 'social_emotional', 'Shows affection to family', 24, 35, 'social_emotional.23.3', 0, 3),
    ('se23_4', 'social_emotional', 'Expresses or understands a range of emotions', 24, 35, 'social_emotional.23.4', 0, 4),
    ('se23_5', 'social_emotional', 'Likes hugs, cuddles or pressure on body', 24, 35, 'social_emotional.23.5', 0, 5),
    ('ap34_1', 'attention_play', 'Plays independently for 3–5 minutes', 36, 47, 'attention_play.34.1', 0, 1),
    ('ap34_2', 'attention_play', 'Follows simple game rules', 36, 47, 'attention_play.34.2', 0, 2),
    ('ap34_3', 'attention_play', 'Engages in pretend play (cooking, driving, shopping)', 36, 47, 'attention_play.34.3', 0, 3),
    ('ap34_4', 'attention_play', 'Transitions between activities without meltdown', 36, 47, 'attention_play.34.4', 0, 4),
    ('ap34_5', 'attention_play', 'Comfortable with turn taking', 36, 47, 'attention_play.34.5', 0, 5),
    ('cog34_1', 'cognitive', 'Completes a 4–6 piece puzzle', 36, 47, 'cognitive.34.1', 0, 1),
    ('cog34_2', 'cognitive', 'Counts objects up to 10', 36, 47, 'cognitive.34.2', 0, 2),
    ('cog34_3', 'cognitive', 'Names and recognizes at least 5 colours', 36, 47, 'cognitive.34.3', 0, 3),
    ('cog34_4', 'cognitive', 'Understands concepts of "more" and "less"', 36, 47, 'cognitive.34.4', 0, 4),
    ('cog34_5', 'cognitive', 'Matches pictures to real objects', 36, 47, 'cognitive.34.5', 0, 5),
    ('dl34_1', 'daily_living', 'Puts arms into sleeves', 36, 47, 'daily_living.34.1', 0, 1),
    ('dl34_2', 'daily_living', 'Tries putting on shoes', 36, 47, 'daily_living.34.2', 0, 2),
    ('dl34_3', 'daily_living', 'Washes hands independently', 36, 47, 'daily_living.34.3', 0, 3),
    ('dl34_4', 'daily_living', 'Comfortable with toilet training', 36, 47, 'daily_living.34.4', 0, 4),
    ('dl34_5', 'daily_living', 'Gets upset with changes to their routine', 36, 47, 'daily_living.34.5', 0, 5),
    ('fm34_1', 'fine_motor', 'Draws circles', 36, 47, 'fine_motor.34.1', 0, 1),
    ('fm34_2', 'fine_motor', 'Builds tall block towers', 36, 47, 'fine_motor.34.2', 0, 2),
    ('fm34_3', 'fine_motor', 'Strings large beads', 36, 47, 'fine_motor.34.3', 0, 3),
    ('fm34_4', 'fine_motor', 'Uses kid safety scissors with adult help', 36, 47, 'fine_motor.34.4', 0, 4),
    ('fm34_5', 'fine_motor', 'Traces letters or numbers', 36, 47, 'fine_motor.34.5', 0, 5),
    ('gm34_1', 'gross_motor', 'Jumps forward', 36, 47, 'gross_motor.34.1', 0, 1),
    ('gm34_2', 'gross_motor', 'Stands on one foot briefly', 36, 47, 'gross_motor.34.2', 0, 2),
    ('gm34_3', 'gross_motor', 'Catches a large ball', 36, 47, 'gross_motor.34.3', 0, 3),
    ('gm34_4', 'gross_motor', 'Walks downstairs alternating feet', 36, 47, 'gross_motor.34.4', 0, 4),
    ('gm34_5', 'gross_motor', 'Runs and changes direction without falling', 36, 47, 'gross_motor.34.5', 0, 5),
    ('sen34_1', 'sensory', 'Comfortable with loud noise (vacuum, blender)', 36, 47, 'sensory.34.1', 0, 1),
    ('sen34_2', 'sensory', 'Comfortable with different textures (sand, grass)', 36, 47, 'sensory.34.2', 0, 2),
    ('sen34_3', 'sensory', 'Comfortable in crowded places', 36, 47, 'sensory.34.3', 0, 3),
    ('sen34_4', 'sensory', 'Comfortable with bright light', 36, 47, 'sensory.34.4', 0, 4),
    ('sen34_5', 'sensory', 'Comfortable playing with water', 36, 47, 'sensory.34.5', 0, 5),
    ('se34_1', 'social_emotional', 'Shows interest in playing with other children', 36, 47, 'social_emotional.34.1', 0, 1),
    ('se34_2', 'social_emotional', 'Shares toys or materials with peers', 36, 47, 'social_emotional.34.2', 0, 2),
    ('se34_3', 'social_emotional', 'Follows basic social rules (greet, say thank you)', 36, 47, 'social_emotional.34.3', 0, 3),
    ('se34_4', 'social_emotional', 'Expresses or understands a range of emotions', 36, 47, 'social_emotional.34.4', 0, 4),
    ('se34_5', 'social_emotional', 'Shows basic empathy (comforts a crying child or adult)', 36, 47, 'social_emotional.34.5', 0, 5),
    ('ap45_1', 'attention_play', 'Focuses on an activity for 5–10 minutes', 48, 71, 'attention_play.45.1', 0, 1),
    ('ap45_2', 'attention_play', 'Plays games with simple rules (snakes & ladders, matching)', 48, 71, 'attention_play.45.2', 0, 2),
    ('ap45_3', 'attention_play', 'Completes simple tasks independently', 48, 71, 'attention_play.45.3', 0, 3),
    ('ap45_4', 'attention_play', 'Sustains attention during a short group instruction (3–5 min)', 48, 71, 'attention_play.45.4', 0, 4),
    ('ap45_5', 'attention_play', 'Waits for their turn without major disruption', 48, 71, 'attention_play.45.5', 0, 5),
    ('cog45_1', 'cognitive', 'Counts to 50', 48, 71, 'cognitive.45.1', 0, 1),
    ('cog45_2', 'cognitive', 'Understands concepts of "first", "next", "last"', 48, 71, 'cognitive.45.2', 0, 2),
    ('cog45_3', 'cognitive', 'Understands big/small, long/short, heavy/light', 48, 71, 'cognitive.45.3', 0, 3),
    ('cog45_4', 'cognitive', 'Completes a 6–10 piece puzzle', 48, 71, 'cognitive.45.4', 0, 4),
    ('cog45_5', 'cognitive', 'Categorizes objects by type (animals, food, vehicles)', 48, 71, 'cognitive.45.5', 0, 5),
    ('dl45_1', 'daily_living', 'Dresses independently including shoes (velcro or slip-on)', 48, 71, 'daily_living.45.1', 0, 1),
    ('dl45_2', 'daily_living', 'Uses the toilet independently (daytime)', 48, 71, 'daily_living.45.2', 0, 2),
    ('dl45_3', 'daily_living', 'Brushes teeth and washes hands independently', 48, 71, 'daily_living.45.3', 0, 3),
    ('dl45_4', 'daily_living', 'Eats with spoon and fork independently', 48, 71, 'daily_living.45.4', 0, 4),
    ('dl45_5', 'daily_living', 'Gets upset with changes to their routine', 48, 71, 'daily_living.45.5', 0, 5),
    ('fm45_1', 'fine_motor', 'Draws basic shapes (circle, square, triangle)', 48, 71, 'fine_motor.45.1', 0, 1),
    ('fm45_2', 'fine_motor', 'Cuts along a straight line with kids safety scissors', 48, 71, 'fine_motor.45.2', 0, 2),
    ('fm45_3', 'fine_motor', 'Buttons large buttons independently', 48, 71, 'fine_motor.45.3', 0, 3),
    ('fm45_4', 'fine_motor', 'Copies a simple pattern with blocks or beads', 48, 71, 'fine_motor.45.4', 0, 4),
    ('fm45_5', 'fine_motor', 'Writes some letters without tracing', 48, 71, 'fine_motor.45.5', 0, 5),
    ('gm45_1', 'gross_motor', 'Hops on one foot at least 3 times in a row', 48, 71, 'gross_motor.45.1', 0, 1),
    ('gm45_2', 'gross_motor', 'Skips or gallops', 48, 71, 'gross_motor.45.2', 0, 2),
    ('gm45_3', 'gross_motor', 'Catches a smaller ball with hands only (no body)', 48, 71, 'gross_motor.45.3', 0, 3),
    ('gm45_4', 'gross_motor', 'Balances for a minimum of 5 seconds', 48, 71, 'gross_motor.45.4', 0, 4),
    ('gm45_5', 'gross_motor', 'Participates in simple running games', 48, 71, 'gross_motor.45.5', 0, 5),
    ('sen45_1', 'sensory', 'Comfortable with loud noise (vacuum, blender)', 48, 71, 'sensory.45.1', 0, 1),
    ('sen45_2', 'sensory', 'Comfortable with different textures (sand, grass)', 48, 71, 'sensory.45.2', 0, 2),
    ('sen45_3', 'sensory', 'Comfortable in crowded places', 48, 71, 'sensory.45.3', 0, 3),
    ('sen45_4', 'sensory', 'Comfortable with bright light', 48, 71, 'sensory.45.4', 0, 4),
    ('sen45_5', 'sensory', 'Comfortable playing with water', 48, 71, 'sensory.45.5', 0, 5),
    ('se45_1', 'social_emotional', 'Plays cooperatively with children', 48, 71, 'social_emotional.45.1', 0, 1),
    ('se45_2', 'social_emotional', 'Can comfort a peer who is upset', 48, 71, 'social_emotional.45.2', 0, 2),
    ('se45_3', 'social_emotional', 'Participates in group activities or circle time', 48, 71, 'social_emotional.45.3', 0, 3),
    ('se45_4', 'social_emotional', 'Expresses or understands a range of emotions', 48, 71, 'social_emotional.45.4', 0, 4),
    ('se45_5', 'social_emotional', 'Understands simple rules of fairness (taking turns, no hitting)', 48, 71, 'social_emotional.45.5', 0, 5),
    ('comm12_0', 'communication', 'Responds to their name', 12, 23, 'communication.12.1', 0, 1),
    ('comm12_1', 'communication', 'Makes sounds like "ba", "ma"', 12, 23, 'communication.12.2', 0, 2),
    ('comm12_2', 'communication', 'Uses gestures (point, wave)', 12, 23, 'communication.12.3', 0, 3),
    ('comm12_3', 'communication', 'Says 1–3 simple words', 12, 23, 'communication.12.4', 0, 4),
    ('comm12_4', 'communication', 'Understands simple words like "no" or "come"', 12, 23, 'communication.12.5', 0, 5),
    ('comm23_0_0', 'communication', 'Says 10–20 words', 24, 35, 'communication.23.1', 0, 1),
    ('comm23_0_1', 'communication', 'Says 1–3 simple words', 24, 35, 'communication.23.1', 1, 1),
    ('comm23_1_0', 'communication', 'Asks for things using words', 24, 35, 'communication.23.2', 0, 2),
    ('comm23_1_1', 'communication', 'Uses gestures (point, wave)', 24, 35, 'communication.23.2', 1, 2),
    ('comm23_2_0', 'communication', 'Follows 1-step instructions like "give me"', 24, 35, 'communication.23.3', 0, 3),
    ('comm23_2_1', 'communication', 'Understands simple words like "no" or "come"', 24, 35, 'communication.23.3', 1, 3),
    ('comm23_3', 'communication', 'Points to objects when named', 24, 35, 'communication.23.4', 0, 4),
    ('comm23_4', 'communication', 'Names familiar objects (ball, car)', 24, 35, 'communication.23.5', 0, 5),
    ('comm34_0_0', 'communication', 'Speaks in short phrases (2–3 words)', 36, 47, 'communication.34.1', 0, 1),
    ('comm34_0_1', 'communication', 'Says 10–20 words', 36, 47, 'communication.34.1', 1, 1),
    ('comm34_0_2', 'communication', 'Says 1–3 simple words', 36, 47, 'communication.34.1', 2, 1),
    ('comm34_1_0', 'communication', 'Answers simple questions in words', 36, 47, 'communication.34.2', 0, 2),
    ('comm34_1_1', 'communication', 'Answers yes/no or by gesture', 36, 47, 'communication.34.2', 1, 2),
    ('comm34_1_2', 'communication', 'Understands simple words like "no" or "come"', 36, 47, 'communication.34.2', 2, 2),
    ('comm34_2_0', 'communication', 'Follows 2-step instructions', 36, 47, 'communication.34.3', 0, 3),
    ('comm34_2_1', 'communication', 'Follows 1-step instructions like "give me"', 36, 47, 'communication.34.3', 1, 3),
    ('comm34_3_0', 'communication', 'Uses words to ask for help', 36, 47, 'communication.34.4', 0, 4),
    ('comm34_3_1', 'communication', 'Asks for things using words or gestures', 36, 47, 'communication.34.4', 1, 4),
    ('comm34_4', 'communication', 'Names or points to common objects and colours', 36, 47, 'communication.34.5', 0, 5),
    ('comm45_0_0', 'communication', 'Speaks in full sentences', 48, 71, 'communication.45.1', 0, 1),
    ('comm45_0_1', 'communication', 'Speaks in short phrases (2–3 words)', 48, 71, 'communication.45.1', 1, 1),
    ('comm45_0_2', 'communication', 'Says 10–20 words', 48, 71, 'communication.45.1', 2, 1),
    ('comm45_1_0', 'communication', 'Follows 3-step instructions', 48, 71, 'communication.45.2', 0, 2),
    ('comm45_1_1', 'communication', 'Follows 1-step instructions like "give me"', 48, 71, 'communication.45.2', 1, 2),
    ('comm45_2', 'communication', 'Expresses feelings using words (happy, sad, angry, scared)', 48, 71, 'communication.45.3', 0, 3),
    ('comm45_3', 'communication', 'Asks "why" or "how" questions to understand things', 48, 71, 'communication.45.4', 0, 4),
    ('comm45_4', 'communication', 'Tells a short story about a recent event in sequence', 48, 71, 'communication.45.5', 0, 5)
) AS s(question_key, domain_code, prompt, age_min_months, age_max_months, slot_key, fallback_level, sort_order)
WHERE v.version = 'v1';

-- Communication: a Not yet (0) on a step moves to the next, simpler step.
INSERT INTO question_fallbacks (question_id, fallback_question_id, trigger_score, priority)
SELECT a.id, b.id, 0, 1
FROM (VALUES
    ('comm23_0_0', 'comm23_0_1'),
    ('comm23_1_0', 'comm23_1_1'),
    ('comm23_2_0', 'comm23_2_1'),
    ('comm34_0_0', 'comm34_0_1'),
    ('comm34_0_1', 'comm34_0_2'),
    ('comm34_1_0', 'comm34_1_1'),
    ('comm34_1_1', 'comm34_1_2'),
    ('comm34_2_0', 'comm34_2_1'),
    ('comm34_3_0', 'comm34_3_1'),
    ('comm45_0_0', 'comm45_0_1'),
    ('comm45_0_1', 'comm45_0_2'),
    ('comm45_1_0', 'comm45_1_1')
) AS f(from_key, to_key)
JOIN question_bank_versions v ON v.version = 'v1'
JOIN questions a ON a.bank_version_id = v.id AND a.question_key = f.from_key
JOIN questions b ON b.bank_version_id = v.id AND b.question_key = f.to_key;

-- ── Eligible questions ───────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION assessment_questions(
    p_child_id      uuid,
    p_assessment_id uuid DEFAULT NULL
)
RETURNS TABLE (
    question_bank_version_id uuid,
    age_months               integer,
    question_id              uuid,
    question_key             text,
    domain_code              text,
    domain_position          integer,
    slot_key                 text,
    fallback_level           smallint,
    sort_order               smallint,
    prompt                   text,
    fallback_question_id     uuid,
    fallback_trigger_score   smallint,
    answer_options           jsonb
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE
    -- Fixed check-in order (Frontend Spec v3, Questionnaire).
    c_domains text[] := ARRAY['fine_motor', 'gross_motor', 'daily_living',
        'sensory', 'attention_play', 'cognitive', 'social_emotional',
        'communication'];
    c_options jsonb := '[{"score":0,"label":"Not yet"},{"score":1,"label":"Sometimes"},{"score":2,"label":"Consistently"}]';
    v_version uuid;
    v_months  integer;
BEGIN
    IF NOT is_active_child_caregiver(p_child_id) THEN
        RAISE EXCEPTION 'not a caregiver of this child' USING ERRCODE = '42501';
    END IF;

    IF p_assessment_id IS NOT NULL THEN
        SELECT a.question_bank_version_id, a.child_age_months
        INTO v_version, v_months
        FROM assessments a
        WHERE a.id = p_assessment_id AND a.child_id = p_child_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'assessment not found' USING ERRCODE = 'P0002';
        END IF;
    ELSE
        SELECT child_age_months(c.date_of_birth) INTO v_months
        FROM children c WHERE c.id = p_child_id AND c.is_active;
        IF NOT child_age_supported(v_months) THEN
            RAISE EXCEPTION 'unsupported age' USING ERRCODE = '22023';
        END IF;
        v_version := active_question_bank_version_id();
        IF v_version IS NULL THEN
            RAISE EXCEPTION 'no active question bank' USING ERRCODE = 'P0002';
        END IF;
    END IF;

    RETURN QUERY
    SELECT v_version,
           v_months,
           q.id,
           q.question_key,
           q.domain_code,
           array_position(c_domains, q.domain_code),
           q.slot_key,
           q.fallback_level,
           q.sort_order,
           q.prompt,
           f.fallback_question_id,
           f.trigger_score,
           c_options
    FROM questions q
    LEFT JOIN LATERAL (
        SELECT qf.fallback_question_id, qf.trigger_score
        FROM question_fallbacks qf
        WHERE qf.question_id = q.id
        ORDER BY qf.priority
        LIMIT 1
    ) f ON true
    WHERE q.bank_version_id = v_version
      AND q.is_active
      AND v_months BETWEEN q.age_min_months AND q.age_max_months
    ORDER BY array_position(c_domains, q.domain_code), q.sort_order,
             q.fallback_level, q.question_key;
END;
$$;

REVOKE ALL ON FUNCTION assessment_questions(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION assessment_questions(uuid, uuid) TO authenticated;
REVOKE ALL ON FUNCTION question_bank_version_locked(uuid) FROM PUBLIC;
