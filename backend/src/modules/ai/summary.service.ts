import { env } from '../../config/env.js';
import { logger } from '../../config/logger.js';
import { AiFailure, generateStructured } from '../../lib/ai-client.js';
import { ApiError } from '../../lib/api-error.js';
import { buildSummaryInput, type SummaryFacts } from './summary.input.js';
import { SUMMARY_SYSTEM_PROMPT } from './summary.prompt.js';
import { checkSummary } from './summary.safety.js';
import {
  DISCLAIMER,
  DOMAIN_NAMES,
  summaryOutputSchema,
  type SummaryInput,
  type SummaryOutput,
} from './summary.schema.js';

export interface SummaryStore {
  canAccess(userId: string, childId: string): Promise<boolean>;
  /** Latest scored check-in with focus areas chosen, or null. */
  loadFacts(childId: string): Promise<{ assessmentId: string; facts: SummaryFacts } | null>;
  latestCompletedRun(
    assessmentId: string,
    promptVersion: string,
    model: string,
  ): Promise<{ id: string; output: SummaryOutput } | null>;
  startRun(run: {
    childId: string;
    assessmentId: string;
    provider: string;
    model: string;
    promptVersion: string;
  }): Promise<string>;
  finishRun(
    id: string,
    result: { status: 'completed' | 'blocked' | 'failed'; output?: SummaryOutput; errorCode?: string },
  ): Promise<void>;
}

export interface SummaryResponse extends SummaryOutput {
  source: 'ai' | 'fallback';
  disclaimer: string;
  run_id: string | null;
}

type Generate = typeof generateStructured;

/**
 * The parent summary for a child's latest check-in (FT-037). The model only
 * writes wording about results and activities already decided; its output
 * is schema-checked and safety-checked before it's saved or returned.
 * Blocked output gets the pre-written explanation; a provider failure is a
 * retryable 503 and never blocks the results themselves.
 */
export async function getSummary(
  userId: string,
  childId: string,
  store: SummaryStore,
  generate: Generate = generateStructured,
  config = { model: env.ANTHROPIC_MODEL, promptVersion: env.ANTHROPIC_PROMPT_VERSION },
): Promise<SummaryResponse> {
  if (!(await store.canAccess(userId, childId))) {
    throw new ApiError(404, 'CHILD_NOT_FOUND', "We couldn't find that child.");
  }
  const loaded = await store.loadFacts(childId);
  if (!loaded) {
    throw new ApiError(
      409,
      'RESULTS_NOT_READY',
      'Finish the check-in and choose three focus areas first.',
    );
  }
  const input = buildSummaryInput(loaded.facts);

  const saved = await store.latestCompletedRun(
    loaded.assessmentId,
    config.promptVersion,
    config.model,
  );
  if (saved && checkSummary(input, saved.output).ok) {
    return { ...saved.output, source: 'ai', disclaimer: DISCLAIMER, run_id: saved.id };
  }

  const runId = await store.startRun({
    childId,
    assessmentId: loaded.assessmentId,
    provider: 'anthropic',
    model: config.model,
    promptVersion: config.promptVersion,
  });

  let output: SummaryOutput;
  try {
    const result = await generate(
      { schema: summaryOutputSchema, system: SUMMARY_SYSTEM_PROMPT, input },
      { model: config.model },
    );
    output = result.output;
  } catch (err) {
    const kind = err instanceof AiFailure ? err.kind : 'provider_error';
    // Kind only: no prompt, output or child details in the logs.
    logger.warn({ runId, kind }, 'ai summary failed');
    await store.finishRun(runId, { status: 'failed', errorCode: kind });
    throw new ApiError(
      503,
      'AI_UNAVAILABLE',
      "The written summary isn't available right now. Your results are saved; try again in a moment.",
    );
  }

  const verdict = checkSummary(input, output);
  if (!verdict.ok) {
    logger.warn({ runId, reason: verdict.reason }, 'ai summary blocked');
    await store.finishRun(runId, { status: 'blocked', errorCode: verdict.reason });
    return { ...fallbackSummary(input), source: 'fallback', disclaimer: DISCLAIMER, run_id: null };
  }

  await store.finishRun(runId, { status: 'completed', output });
  return { ...output, source: 'ai', disclaimer: DISCLAIMER, run_id: runId };
}

/** The pre-written explanation shown when the model's output is blocked. */
export function fallbackSummary(input: SummaryInput): SummaryOutput {
  const names = input.focus_areas.map((f) => DOMAIN_NAMES[f.domain]);
  const list =
    names.length > 1 ? `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}` : names[0];
  return {
    summary:
      `Thanks for sharing what you see at home. Your focus areas are ${list}. ` +
      "Today's activities are picked for those areas and for your child's age.",
    strengths: input.domains
      .filter((d) => d.section === 'strengths')
      .map((d) => ({
        domain_code: d.domain,
        text: `You've noticed these ${DOMAIN_NAMES[d.domain].toLowerCase()} skills showing up often.`,
      })),
    focus_areas: input.focus_areas.map((f) => ({
      domain_code: f.domain,
      text: `Short, playful practice at home is a good way to build ${DOMAIN_NAMES[f.domain].toLowerCase()} skills.`,
    })),
    activity_rationales: input.activities.map((a) => ({
      activity_id: a.activity_id,
      text: `Practises ${a.target_skill.charAt(0).toLowerCase()}${a.target_skill.slice(1)}.`,
    })),
  };
}
