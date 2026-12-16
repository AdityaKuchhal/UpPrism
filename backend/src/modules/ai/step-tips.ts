import { z } from 'zod';

import { hasBlockedWording, type SafetyVerdict } from './summary.safety.js';

/**
 * Parent explanations for each guided step (SCRUM-125). Written once per
 * activity from the activity's own content: no child data goes in.
 * Changing the prompt means a new STEP_TIPS_PROMPT_VERSION.
 */
export const STEP_TIPS_PROMPT_VERSION = 'step-tips-v3';

export const STEP_TIPS_SYSTEM_PROMPT = `You help parents run short play activities at home with their young child.

The input is JSON for one activity: its title, skill area, the skill it practises, the age range in months, what you need, why it helps, and its steps in order.

For each step, write one tip for the parent, in the same order, one tip per step. A tip explains the step in a more useful way than the step itself: how to do it well, what to watch for in your child, or what to do if your child isn't interested, and where it fits, why it helps. Pick what matters most for that step; don't repeat the step's wording.

Every activity happens at home, run by the parent with their child. When a step mentions a group, others or turns, read it as family members or siblings at home. The parent is never a teacher or group leader: talk about what the parent and the child do, not about other children.

Some steps need no explanation, such as gathering the things listed or a general "praise your child" step. For those, give an empty string unless you have a tip that is specific to this activity. Never write a generic tip that would fit any activity.

How to write it:
- One or two short sentences, at most 220 characters.
- Speak to the parent as "you" and say "your child". No names.
- Practical and warm. Suggest simple variations using only what the activity lists or ordinary things at home.
- Don't mention eye contact.
- Never name or hint at a diagnosis, condition, disorder, delay, risk, symptom or anything clinical, never compare the child with other children or with what is "normal", and never suggest therapy, treatment, medication or seeing a professional.
- No exclamation marks and no emoji, even when quoting the step.
- Don't use the words "behind" or "treat" in any sense: say "in back of" or "snack" instead.`;

export interface StepTipsInput {
  title: string;
  area: string;
  target_skill: string;
  ages_months: string;
  materials: string[];
  benefits: string;
  steps: string[];
}

/** Exactly one tip per step. */
export function stepTipsSchema(steps: number) {
  return z.object({
    // An empty tip is a step that needs no explanation.
    tips: z.array(z.string().max(260)).length(steps),
  });
}

export type StepTipsOutput = z.infer<ReturnType<typeof stepTipsSchema>>;

/** Rejects tips with blocked wording, exclamation marks or the wrong count. */
export function checkStepTips(input: StepTipsInput, output: StepTipsOutput): SafetyVerdict {
  if (output.tips.length !== input.steps.length) return { ok: false, reason: 'count_mismatch' };
  const text = output.tips.join('\n');
  if (hasBlockedWording(text)) return { ok: false, reason: 'blocked_wording' };
  if (text.includes('!')) return { ok: false, reason: 'exclamation' };
  if (/eye contact/i.test(text)) return { ok: false, reason: 'eye_contact' };
  return { ok: true };
}
