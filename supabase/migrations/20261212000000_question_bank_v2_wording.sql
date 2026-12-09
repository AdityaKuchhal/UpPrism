-- SCRUM-114: question bank v2, the V2 deck wording.
--
-- Same 172 questions as v1 (keys, domains, age bands, slots, levels, order
-- and Communication fallbacks); only the wording changes. Each prompt is
-- now a question to the parent with a one-line example under it
-- (helper_text). v1 stays as it is for check-ins already bound to it;
-- start_assessment() moves an unsubmitted v1 draft to v2 on its next call.
--
-- Prompts and helper notes use three tokens the app fills in:
--   {name}  the child's preferred name
--   {their} her / his / their
--   {them}  her / him / them

ALTER TABLE questions ADD COLUMN helper_text text;

INSERT INTO question_bank_versions (version, description, status)
VALUES ('v2', 'V2 deck wording: questions to the parent with an example under each. Same items as v1.',
        'draft');

INSERT INTO questions (bank_version_id, question_key, domain_code, prompt, helper_text,
                       age_min_months, age_max_months, slot_key, fallback_level, sort_order)
SELECT v2.id, q.question_key, q.domain_code, w.prompt, w.helper_text,
       q.age_min_months, q.age_max_months, q.slot_key, q.fallback_level, q.sort_order
FROM (VALUES
    ('ap12_1', 'Does {name} stay with one toy for about 30 seconds?', 'Like shaking a rattle or turning a toy over before moving on.'),
    ('ap12_2', 'Does {name} explore toys by touching or mouthing them?', 'Like squeezing, banging or tasting a new toy to see what it does.'),
    ('ap12_3', 'Does {name} look at you for a moment while you play together?', 'A short glance at your face is enough, even a second or two.'),
    ('ap12_4', 'Does {name} take turns with you in simple play?', 'Like rolling a ball back and forth, or passing a toy and waiting for it back.'),
    ('ap12_5', 'Does {name} look up when you say {their} name during play?', 'Even when {their} attention is on a toy.'),
    ('cog12_1', 'Does {name} recognize familiar people?', 'Like smiling or reaching for a grandparent or a regular sitter.'),
    ('cog12_2', 'Does {name} look for a toy you''ve hidden?', 'Like lifting a cloth or cup after watching you hide a toy under it.'),
    ('cog12_3', 'Does {name} match simple things that look the same?', 'Like putting two of the same blocks or pictures together.'),
    ('cog12_4', 'Does {name} recognize {their} favourite toys?', 'Like going to get {their} teddy, or getting excited at the sight of it.'),
    ('cog12_5', 'Does {name} copy a simple action you show {them}?', 'Like clapping, waving or patting a doll after you do it.'),
    ('dl12_1', 'Does {name} hold {their} own bottle or sippy cup?', 'Holding it up to drink without you supporting it.'),
    ('dl12_2', 'Does {name} help push {their} arm through a sleeve?', 'Pushing through while you hold the shirt counts.'),
    ('dl12_3', 'Does {name} try brushing teeth or washing hands with your help?', 'Like holding the toothbrush or rubbing hands under the tap with you.'),
    ('dl12_4', 'Does {name} sit on the potty with support?', 'Sitting for a short while with you nearby or holding {them} steady.'),
    ('dl12_5', 'Does {name} cope with changes to {their} routine?', 'Like a different nap time, a new place or a missed step, without a long upset.'),
    ('fm12_1', 'Does {name} hold a toy with both hands?', 'Like holding a ball or a big block with a hand on each side.'),
    ('fm12_2', 'Does {name} stack 2 or 3 blocks?', 'A small tower that stays up, even for a moment.'),
    ('fm12_3', 'Does {name} turn the pages of a book?', 'Board-book pages count, even a few at a time.'),
    ('fm12_4', 'Does {name} put things into a container?', 'Like dropping blocks into a bucket or a spoon into a cup.'),
    ('fm12_5', 'Does {name} scribble with a crayon?', 'Any marks on paper count, not shapes.'),
    ('gm12_1', 'Does {name} stand without holding on?', 'Standing on {their} own for a few seconds, without furniture or your hand.'),
    ('gm12_2', 'Does {name} walk on {their} own?', 'Several steps across a room without holding on.'),
    ('gm12_3', 'Does {name} push a toy while walking?', 'Like a push cart, a walker toy or a toy stroller.'),
    ('gm12_4', 'Does {name} throw a ball forward?', 'Any throw that goes forward, not just dropping it.'),
    ('gm12_5', 'Does {name} climb onto furniture?', 'Like getting up onto the sofa or a low chair without help.'),
    ('sen12_1', 'Does {name} cope with loud music?', 'Like music at a party or in the car, without getting very upset.'),
    ('sen12_2', 'Does {name} cope with different textures?', 'Like touching sand, grass, play dough or sticky food.'),
    ('sen12_3', 'Does {name} cope in crowded places?', 'Like a busy shop, a party or a playground with lots of children.'),
    ('sen12_4', 'Does {name} cope with bright light?', 'Like sunshine outside or bright lights indoors, without covering {their} eyes or crying.'),
    ('sen12_5', 'Does {name} enjoy playing with water?', 'Like splashing in the bath or pouring water from cups.'),
    ('se12_1', 'Does {name} smile at familiar people?', 'Like smiling when a parent or grandparent comes into the room.'),
    ('se12_2', 'Does {name} enjoy playing with you?', 'Like laughing during peekaboo or tickles, or wanting more.'),
    ('se12_3', 'Does {name} show you toys?', 'Holding up or bringing a toy just to share it with you.'),
    ('se12_4', 'Does {name} show or understand different feelings?', 'Like happy, sad or cross, or noticing when you''re upset.'),
    ('se12_5', 'Does {name} like hugs, cuddles or firm pressure?', 'Like leaning in for a cuddle or enjoying being wrapped in a blanket.'),
    ('ap23_1', 'Does {name} respond when you say "show me" or "where is" during play?', 'Like pointing to the dog when you ask "where''s the dog?".'),
    ('ap23_2', 'Does {name} switch from one toy to another without a meltdown?', 'Like moving on when you offer a new toy or it''s time to tidy one away.'),
    ('ap23_3', 'Does {name} repeat simple pretend actions?', 'Like feeding a doll, stirring a pot or putting teddy to bed.'),
    ('ap23_4', 'Does {name} stay with one activity for more than a few minutes?', 'Like a puzzle, stacking cups or a picture book.'),
    ('ap23_5', 'Does {name} sit for a short activity with you for 2 to 3 minutes?', 'Like a story, a shape sorter or play dough at the table.'),
    ('cog23_1', 'Does {name} recognize colours and shapes?', 'Like picking out the red one or the circle when you ask.'),
    ('cog23_2', 'Does {name} sort things by colour or shape?', 'Like putting all the red blocks together.'),
    ('cog23_3', 'Does {name} finish a simple puzzle?', 'Like an inset puzzle with 2 to 4 large pieces.'),
    ('cog23_4', 'Does {name} point to body parts when you name them?', 'Like nose, eyes, tummy or toes.'),
    ('cog23_5', 'Does {name} recognize everyday things and {their} own belongings?', 'Like knowing which cup, shoes or blanket are {their} own.'),
    ('dl23_1', 'Does {name} drink from an open cup?', 'Some spills are fine.'),
    ('dl23_2', 'Does {name} use a spoon with little spilling?', 'Getting most of it to {their} mouth.'),
    ('dl23_3', 'Does {name} take off simple clothes?', 'Like pulling off a hat, socks or an open jacket.'),
    ('dl23_4', 'Does {name} try brushing teeth or washing hands with your help?', 'Like holding the toothbrush or rubbing hands under the tap with you.'),
    ('dl23_5', 'Does {name} let you know when it''s time for the toilet?', 'With a word, a sign or by going to the bathroom.'),
    ('fm23_1', 'Does {name} stack 5 or 6 blocks?', 'A tower that stays up, even for a moment.'),
    ('fm23_2', 'Does {name} draw simple lines?', 'Up-and-down or side-to-side lines, not just scribbles.'),
    ('fm23_3', 'Does {name} snip paper with child scissors while you help?', 'Small snips count, with you holding the paper or the scissors.'),
    ('fm23_4', 'Does {name} pick up small things with {their} thumb and finger?', 'Like a raisin, a piece of cereal or a button. Not a whole-hand grab.'),
    ('fm23_5', 'Does {name} pull off {their} socks or loose shoes?', 'Without you starting them off.'),
    ('gm23_1', 'Does {name} run a short distance?', 'A few quick steps across a room or the garden.'),
    ('gm23_2', 'Does {name} kick a ball?', 'Kicking it forward while standing, without holding on.'),
    ('gm23_3', 'Does {name} jump with both feet?', 'Both feet leaving the ground together, even a little.'),
    ('gm23_4', 'Does {name} walk up stairs with some support?', 'Holding a rail or your hand is fine.'),
    ('gm23_5', 'Does {name} throw a ball overhand with some aim?', 'Throwing from above the shoulder, roughly toward you.'),
    ('sen23_1', 'Does {name} cope with everyday loud noises?', 'Like the vacuum, a blender or a hand dryer, without getting very upset.'),
    ('sen23_2', 'Does {name} cope with different textures?', 'Like walking on grass or sand, or touching play dough.'),
    ('sen23_3', 'Does {name} cope in crowded places?', 'Like a busy shop, a party or a playground with lots of children.'),
    ('sen23_4', 'Does {name} cope with bright light?', 'Like sunshine outside or bright lights indoors, without covering {their} eyes or crying.'),
    ('sen23_5', 'Does {name} enjoy playing with water?', 'Like splashing in the bath, pouring or playing at a water table.'),
    ('se23_1', 'Does {name} play alongside other children?', 'Playing near them with {their} own toys counts, even without playing together.'),
    ('se23_2', 'Does {name} get excited to see familiar children?', 'Like a cousin, a friend from nursery or a neighbour.'),
    ('se23_3', 'Does {name} show affection to family?', 'Like hugs, kisses or climbing onto a lap.'),
    ('se23_4', 'Does {name} show or understand different feelings?', 'Like happy, sad or cross, or noticing when you''re upset.'),
    ('se23_5', 'Does {name} like hugs, cuddles or firm pressure?', 'Like leaning in for a cuddle or enjoying being wrapped in a blanket.'),
    ('ap34_1', 'Does {name} play on {their} own for 3 to 5 minutes?', 'Without needing you to join in or keep things going.'),
    ('ap34_2', 'Does {name} follow simple game rules?', 'Like stop and go, or waiting for "ready, steady, go".'),
    ('ap34_3', 'Does {name} play pretend?', 'Like cooking, driving a car or going shopping.'),
    ('ap34_4', 'Does {name} move from one activity to the next without a meltdown?', 'Like leaving the park, or stopping play for a bath or a meal.'),
    ('ap34_5', 'Does {name} take turns in play?', 'Like waiting while you have a go, then having {their} turn.'),
    ('cog34_1', 'Does {name} finish a 4 to 6 piece puzzle?', 'A jigsaw or inset puzzle, with little or no help.'),
    ('cog34_2', 'Does {name} count things up to 10?', 'Pointing to each one while counting, like steps or blocks.'),
    ('cog34_3', 'Does {name} name at least 5 colours?', 'Saying or pointing to them when you ask.'),
    ('cog34_4', 'Does {name} understand "more" and "less"?', 'Like knowing which plate has more grapes.'),
    ('cog34_5', 'Does {name} match pictures to real things?', 'Like finding a real spoon after seeing one in a book.'),
    ('dl34_1', 'Does {name} put {their} arms into sleeves?', 'When you hold up a coat or top.'),
    ('dl34_2', 'Does {name} try putting on {their} shoes?', 'Trying counts, even on the wrong foot.'),
    ('dl34_3', 'Does {name} wash {their} hands on {their} own?', 'Soap, rinse and dry, with you just nearby.'),
    ('dl34_4', 'Is {name} getting on with toilet training?', 'Like using the potty or toilet some of the time, with reminders.'),
    ('dl34_5', 'Does {name} cope with changes to {their} routine?', 'Like a different nap time, a new place or a missed step, without a long upset.'),
    ('fm34_1', 'Does {name} draw circles?', 'A closed round shape, even a wobbly one.'),
    ('fm34_2', 'Does {name} build tall block towers?', 'A tower of 8 or more blocks.'),
    ('fm34_3', 'Does {name} thread large beads?', 'Getting a string or lace through beads or pasta tubes.'),
    ('fm34_4', 'Does {name} use child safety scissors while you help?', 'Opening and closing the scissors to make cuts in paper.'),
    ('fm34_5', 'Does {name} trace letters or numbers?', 'Going over dotted or light lines with a pencil or crayon.'),
    ('gm34_1', 'Does {name} jump forward?', 'A jump with both feet that moves {them} forward.'),
    ('gm34_2', 'Does {name} stand on one foot for a moment?', 'Even for a second or two.'),
    ('gm34_3', 'Does {name} catch a large ball?', 'Catching with arms or body is fine.'),
    ('gm34_4', 'Does {name} walk down stairs with one foot on each step?', 'Alternating feet, holding a rail is fine.'),
    ('gm34_5', 'Does {name} run and change direction without falling?', 'Like during chasing games.'),
    ('sen34_1', 'Does {name} cope with everyday loud noises?', 'Like the vacuum, a blender or a hand dryer, without getting very upset.'),
    ('sen34_2', 'Does {name} cope with different textures?', 'Like walking on grass or sand, or touching play dough.'),
    ('sen34_3', 'Does {name} cope in crowded places?', 'Like a busy shop, a party or a playground with lots of children.'),
    ('sen34_4', 'Does {name} cope with bright light?', 'Like sunshine outside or bright lights indoors, without covering {their} eyes or crying.'),
    ('sen34_5', 'Does {name} enjoy playing with water?', 'Like splashing in the bath, pouring or playing at a water table.'),
    ('se34_1', 'Does {name} show interest in playing with other children?', 'Like watching them, joining in or bringing them a toy.'),
    ('se34_2', 'Does {name} share toys with other children?', 'Letting another child have a turn or use some of the toys.'),
    ('se34_3', 'Does {name} follow simple social rules?', 'Like saying hello, bye or thank you, sometimes with a reminder.'),
    ('se34_4', 'Does {name} show or understand different feelings?', 'Like happy, sad, cross or scared, or noticing when someone is upset.'),
    ('se34_5', 'Does {name} try to comfort someone who is upset?', 'Like patting, hugging or bringing a toy to someone who is crying.'),
    ('ap45_1', 'Does {name} focus on one activity for 5 to 10 minutes?', 'Like drawing, building or a puzzle.'),
    ('ap45_2', 'Does {name} play games with simple rules?', 'Like snakes and ladders or a matching game.'),
    ('ap45_3', 'Does {name} finish simple tasks on {their} own?', 'Like putting toys away or finishing a drawing.'),
    ('ap45_4', 'Does {name} pay attention during short group instructions?', 'Like listening for 3 to 5 minutes at nursery or in a class.'),
    ('ap45_5', 'Does {name} wait for {their} turn without a big upset?', 'Like in a game, on the slide or in a queue.'),
    ('cog45_1', 'Does {name} count to 50?', 'Out loud, with a few slips.'),
    ('cog45_2', 'Does {name} understand "first", "next" and "last"?', 'Like "first shoes, next coat, last out the door".'),
    ('cog45_3', 'Does {name} understand opposites like big and small?', 'Like long and short, or heavy and light.'),
    ('cog45_4', 'Does {name} finish a 6 to 10 piece puzzle?', 'A jigsaw, with little or no help.'),
    ('cog45_5', 'Does {name} group things by type?', 'Like animals, food or vehicles.'),
    ('dl45_1', 'Does {name} get dressed on {their} own, including shoes?', 'Velcro or slip-on shoes. Help with buttons or zips is fine.'),
    ('dl45_2', 'Does {name} use the toilet on {their} own during the day?', 'Including pulling clothes down and up.'),
    ('dl45_3', 'Does {name} brush teeth and wash hands on {their} own?', 'You might still check or finish off teeth.'),
    ('dl45_4', 'Does {name} eat with a spoon and fork on {their} own?', 'Getting most food to {their} mouth.'),
    ('dl45_5', 'Does {name} cope with changes to {their} routine?', 'Like a different nap time, a new place or a missed step, without a long upset.'),
    ('fm45_1', 'Does {name} draw basic shapes?', 'Like a circle, a square or a triangle.'),
    ('fm45_2', 'Does {name} cut along a straight line with child safety scissors?', 'Staying close to the line.'),
    ('fm45_3', 'Does {name} do up large buttons on {their} own?', 'Like on a coat or cardigan.'),
    ('fm45_4', 'Does {name} copy a simple pattern with blocks or beads?', 'Like red, blue, red, blue.'),
    ('fm45_5', 'Does {name} write some letters without tracing?', 'Like the letters in {their} name.'),
    ('gm45_1', 'Does {name} hop on one foot at least 3 times in a row?', 'Without putting the other foot down.'),
    ('gm45_2', 'Does {name} skip or gallop?', 'Any skip or gallop counts, even an uneven one.'),
    ('gm45_3', 'Does {name} catch a smaller ball with just {their} hands?', 'Like a tennis-sized ball, without trapping it against {their} body.'),
    ('gm45_4', 'Does {name} balance on one foot for at least 5 seconds?', 'Without holding on.'),
    ('gm45_5', 'Does {name} join in simple running games?', 'Like tag or races.'),
    ('sen45_1', 'Does {name} cope with everyday loud noises?', 'Like the vacuum, a blender or a hand dryer, without getting very upset.'),
    ('sen45_2', 'Does {name} cope with different textures?', 'Like walking on grass or sand, or touching glue or paint.'),
    ('sen45_3', 'Does {name} cope in crowded places?', 'Like a busy shop, a party or a playground with lots of children.'),
    ('sen45_4', 'Does {name} cope with bright light?', 'Like sunshine outside or bright lights indoors, without covering {their} eyes or crying.'),
    ('sen45_5', 'Does {name} enjoy playing with water?', 'Like swimming, splashing or water play.'),
    ('se45_1', 'Does {name} play together with other children?', 'Like building something together or sharing a game.'),
    ('se45_2', 'Does {name} comfort another child who is upset?', 'Like a hug, kind words or getting a grown-up.'),
    ('se45_3', 'Does {name} join in group activities?', 'Like circle time, songs or group games.'),
    ('se45_4', 'Does {name} show or understand different feelings?', 'Like happy, sad, cross or scared, and why someone might feel that way.'),
    ('se45_5', 'Does {name} understand simple rules of fairness?', 'Like taking turns or not hitting.'),
    ('comm12_0', 'Does {name} respond to {their} name?', 'Like turning to look at you when you call.'),
    ('comm12_1', 'Does {name} make sounds like "ba" or "ma"?', 'Babbling counts.'),
    ('comm12_2', 'Does {name} use gestures?', 'Like pointing, waving or reaching up to be picked up.'),
    ('comm12_3', 'Does {name} say 1 to 3 simple words?', 'Like "mama", "ball" or "up", even if not said clearly.'),
    ('comm12_4', 'Does {name} understand simple words like "no" or "come"?', 'Like stopping or coming over when you say it.'),
    ('comm23_0_0', 'Does {name} say 10 to 20 words?', 'Words you recognize, even if not said clearly.'),
    ('comm23_0_1', 'Does {name} say 1 to 3 simple words?', 'Like "mama", "ball" or "up", even if not said clearly.'),
    ('comm23_1_0', 'Does {name} ask for things using words?', 'Like "milk" or "more".'),
    ('comm23_1_1', 'Does {name} use gestures?', 'Like pointing, waving or reaching up to be picked up.'),
    ('comm23_2_0', 'Does {name} follow 1-step instructions?', 'Like "give me the ball" or "get your shoes".'),
    ('comm23_2_1', 'Does {name} understand simple words like "no" or "come"?', 'Like stopping or coming over when you say it.'),
    ('comm23_3', 'Does {name} point to things when you name them?', 'Like pointing to the dog when you say "where''s the dog?".'),
    ('comm23_4', 'Does {name} name familiar things?', 'Like ball, car or cup.'),
    ('comm34_0_0', 'Does {name} speak in short phrases?', '2 or 3 words together, like "more milk" or "daddy go".'),
    ('comm34_0_1', 'Does {name} say 10 to 20 words?', 'Words you recognize, even if not said clearly.'),
    ('comm34_0_2', 'Does {name} say 1 to 3 simple words?', 'Like "mama", "ball" or "up", even if not said clearly.'),
    ('comm34_1_0', 'Does {name} answer simple questions in words?', 'Like "what''s that?" or "where''s teddy?".'),
    ('comm34_1_1', 'Does {name} answer yes or no, by word or gesture?', 'Like nodding or shaking {their} head.'),
    ('comm34_1_2', 'Does {name} understand simple words like "no" or "come"?', 'Like stopping or coming over when you say it.'),
    ('comm34_2_0', 'Does {name} follow 2-step instructions?', 'Like "pick up your shoes and put them by the door".'),
    ('comm34_2_1', 'Does {name} follow 1-step instructions?', 'Like "give me the ball" or "get your shoes".'),
    ('comm34_3_0', 'Does {name} use words to ask for help?', 'Like "help me" or "open".'),
    ('comm34_3_1', 'Does {name} ask for things using words or gestures?', 'Like saying "milk" or pointing at a snack.'),
    ('comm34_4', 'Does {name} name or point to common things and colours?', 'Like "car", "dog" or "red".'),
    ('comm45_0_0', 'Does {name} speak in full sentences?', 'Like "I want to go to the park".'),
    ('comm45_0_1', 'Does {name} speak in short phrases?', '2 or 3 words together, like "more milk" or "daddy go".'),
    ('comm45_0_2', 'Does {name} say 10 to 20 words?', 'Words you recognize, even if not said clearly.'),
    ('comm45_1_0', 'Does {name} follow 3-step instructions?', 'Like "get your coat, put on your shoes and wait by the door".'),
    ('comm45_1_1', 'Does {name} follow 1-step instructions?', 'Like "give me the ball" or "get your shoes".'),
    ('comm45_2', 'Does {name} use words for feelings?', 'Like "I''m happy", "I''m sad", angry or scared.'),
    ('comm45_3', 'Does {name} ask "why" or "how" questions?', 'Like "why is it raining?" or "how does it work?".'),
    ('comm45_4', 'Does {name} tell you about something that happened, in order?', 'Like a trip to the park, from start to finish.')
) AS w(question_key, prompt, helper_text)
JOIN question_bank_versions v1 ON v1.version = 'v1'
JOIN question_bank_versions v2 ON v2.version = 'v2'
JOIN questions q ON q.bank_version_id = v1.id AND q.question_key = w.question_key
WHERE q.is_active;

INSERT INTO question_fallbacks (question_id, fallback_question_id, trigger_score, priority)
SELECT a2.id, b2.id, f.trigger_score, f.priority
FROM question_fallbacks f
JOIN questions a1 ON a1.id = f.question_id
JOIN questions b1 ON b1.id = f.fallback_question_id
JOIN question_bank_versions v1 ON v1.id = a1.bank_version_id AND v1.version = 'v1'
JOIN question_bank_versions v2 ON v2.version = 'v2'
JOIN questions a2 ON a2.bank_version_id = v2.id AND a2.question_key = a1.question_key
JOIN questions b2 ON b2.bank_version_id = v2.id AND b2.question_key = b1.question_key;

-- Every v1 question and fallback must have come across.
DO $$
DECLARE
    v_q1 integer; v_q2 integer; v_f1 integer; v_f2 integer;
BEGIN
    SELECT count(*) FILTER (WHERE v.version = 'v1' AND q.is_active),
           count(*) FILTER (WHERE v.version = 'v2')
    INTO v_q1, v_q2
    FROM questions q JOIN question_bank_versions v ON v.id = q.bank_version_id;

    SELECT count(*) FILTER (WHERE v.version = 'v1'),
           count(*) FILTER (WHERE v.version = 'v2')
    INTO v_f1, v_f2
    FROM question_fallbacks f
    JOIN questions q ON q.id = f.question_id
    JOIN question_bank_versions v ON v.id = q.bank_version_id;

    IF v_q1 <> v_q2 OR v_f1 <> v_f2 THEN
        RAISE EXCEPTION 'bank v2 is incomplete: % of % questions, % of % fallbacks',
            v_q2, v_q1, v_f2, v_f1;
    END IF;
END;
$$;

UPDATE question_bank_versions SET status = 'retired' WHERE version = 'v1';
UPDATE question_bank_versions SET status = 'active', published_at = now() WHERE version = 'v2';

-- ── Eligible questions: add helper_text ──────────────────────────────────
DROP FUNCTION assessment_questions(uuid, uuid);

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
    helper_text              text,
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
           q.helper_text,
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
