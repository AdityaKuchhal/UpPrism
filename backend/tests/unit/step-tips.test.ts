import { describe, expect, it } from 'vitest';

import { checkStepTips, stepTipsSchema, type StepTipsInput } from '../../src/modules/ai/step-tips.js';

const input: StepTipsInput = {
  title: 'Bead Copy',
  area: 'fine motor',
  target_skill: 'Copies a simple pattern',
  ages_months: '36-59',
  materials: ['Large beads', 'String'],
  benefits: 'Builds finger control.',
  steps: ['Show a pattern.', 'Let them copy it.'],
};

describe('step tips', () => {
  it('needs exactly one tip per step', () => {
    const schema = stepTipsSchema(2);
    expect(schema.safeParse({ tips: ['a', 'b'] }).success).toBe(true);
    expect(schema.safeParse({ tips: ['a'] }).success).toBe(false);
    expect(schema.safeParse({ tips: ['', 'b'] }).success).toBe(true);
  });

  it('passes plain, practical tips', () => {
    expect(
      checkStepTips(input, {
        tips: ['Start with two colours so the pattern is easy to see.', 'Let your child go at their own pace.'],
      }),
    ).toEqual({ ok: true });
  });

  it.each([
    ['This can help with a fine motor delay.', 'blocked_wording'],
    ['An occupational therapist may suggest this.', 'blocked_wording'],
    ['Great job!', 'exclamation'],
    ['Sit side by side so the toy is the focus rather than eye contact.', 'eye_contact'],
  ])('rejects "%s"', (tip, reason) => {
    expect(checkStepTips(input, { tips: ['Fine.', tip] })).toEqual({ ok: false, reason });
  });
});
