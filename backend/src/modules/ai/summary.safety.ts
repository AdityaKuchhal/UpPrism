import type { SummaryInput, SummaryOutput } from './summary.schema.js';

/**
 * Wording the summary must never use (FT-037, TRD 3.4): diagnoses, risk
 * labels, clinical conclusions and treatment instructions. Matched on the
 * whole output, case-insensitively.
 */
const BLOCKED: RegExp[] = [
  /autis/i,
  /\basd\b/i,
  /\badhd\b/i,
  /spectrum/i,
  /diagnos/i,
  /disorder/i,
  /\bdelay/i,
  /deficit/i,
  /disabilit/i,
  /syndrome/i,
  /symptom/i,
  /red flag/i,
  /\bat[- ]risk\b/i,
  /\brisk of\b/i,
  /abnormal/i,
  /impair/i,
  /patholog/i,
  /therap/i,
  /\btreat(ment|ed|ing|s)?\b/i,
  /\bcure/i,
  /medicat/i,
  /prescri/i,
  /clinical/i,
  /\bbehind\b/i,
  /below (average|normal|age)/i,
  /\bnormal for\b/i,
  /\bconcern(ing)?\b/i,
];

/** True when the text uses any wording the app never shows (see BLOCKED). */
export function hasBlockedWording(text: string): boolean {
  return BLOCKED.some((pattern) => pattern.test(text));
}

export type SafetyVerdict = { ok: true } | { ok: false; reason: string };

/**
 * Rejects output that uses blocked wording or talks about anything it
 * wasn't given: focus areas must be exactly the chosen three, strengths only
 * domains placed as strengths, and one rationale per given activity.
 */
export function checkSummary(input: SummaryInput, output: SummaryOutput): SafetyVerdict {
  const text = [
    output.summary,
    ...output.strengths.map((s) => s.text),
    ...output.focus_areas.map((f) => f.text),
    ...output.activity_rationales.map((r) => r.text),
  ].join('\n');
  if (hasBlockedWording(text)) return { ok: false, reason: 'blocked_wording' };

  const focus = input.focus_areas.map((f) => f.domain).sort();
  const gotFocus = output.focus_areas.map((f) => f.domain_code).sort();
  if (focus.join() !== gotFocus.join()) return { ok: false, reason: 'focus_mismatch' };

  const strengths = new Set(
    input.domains.filter((d) => d.section === 'strengths').map((d) => d.domain),
  );
  if (output.strengths.some((s) => !strengths.has(s.domain_code))) {
    return { ok: false, reason: 'unknown_strength' };
  }

  const ids = input.activities.map((a) => a.activity_id).sort();
  const gotIds = output.activity_rationales.map((r) => r.activity_id).sort();
  if (ids.join() !== gotIds.join()) return { ok: false, reason: 'activity_mismatch' };

  return { ok: true };
}
