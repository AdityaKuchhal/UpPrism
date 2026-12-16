import { env } from '../../config/env.js';
import { logger } from '../../config/logger.js';
import { AiFailure, generateStructured, type TokenUsage } from '../../lib/ai-client.js';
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
  /** The parent has an active 'ai_processing' consent (FT-056). */
  hasAiConsent(userId: string): Promise<boolean>;
  /** Latest scored check-in with focus areas chosen, or null. */
  loadFacts(childId: string): Promise<{ assessmentId: string; facts: SummaryFacts } | null>;
  /** Runs for this check-in since a time, newest first (status and start only). */
  recentRuns(
    assessmentId: string,
    sinceIso: string,
  ): Promise<{ status: string; created_at: string }[]>;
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
    result: {
      status: 'completed' | 'blocked' | 'failed';
      output?: SummaryOutput;
      errorCode?: string;
      usage?: TokenUsage;
    },
  ): Promise<void>;
}

export interface SummaryResponse extends SummaryOutput {
  source: 'ai' | 'fallback';
  disclaimer: string;
  run_id: string | null;
  /** True when asking again later may get the written summary. */
  retryable: boolean;
  /** Seconds the app should wait before asking again; null when retryable is false. */
  retry_after_seconds: number | null;
}

/** One provider call per check-in per minute, at most five failed tries a day (FT-038). */
export const RETRY_COOLDOWN_SECONDS = 60;
export const MAX_FAILED_TRIES_PER_DAY = 5;

const TRANSIENT = new Set([
  'timeout',
  'rate_limited',
  'overloaded',
  'invalid_output',
  'provider_error',
]);

type Generate = typeof generateStructured;

/**
 * The parent summary for a child's latest check-in (FT-037). The model only
 * writes wording about results and activities already decided; its output
 * is schema-checked and safety-checked before it's saved or returned.
 * Blocked output or a provider failure gets the pre-written explanation
 * (FT-038), so the parent never sees a blank; failures say whether and when
 * to try again. Nothing here touches recommendations, so a retry can't
 * create duplicate activity rows.
 */
export async function getSummary(
  userId: string,
  childId: string,
  store: SummaryStore,
  generate: Generate = generateStructured,
  config = {
    model: env.ANTHROPIC_MODEL,
    promptVersion: env.ANTHROPIC_PROMPT_VERSION,
  },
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

  // Summaries are opt-in: without consent nothing goes to the provider and
  // the parent gets the pre-written wording.
  if (!(await store.hasAiConsent(userId))) {
    return fallback(input, false);
  }

  const saved = await store.latestCompletedRun(
    loaded.assessmentId,
    config.promptVersion,
    config.model,
  );
  if (saved && checkSummary(input, saved.output).ok) {
    return { ...saved.output, ...aiMeta(saved.id) };
  }

  // Rate-limit tries: a run started in the last minute (in flight or failed)
  // means no new provider call, so repeated taps can't stack up calls or rows.
  const now = Date.now();
  const recent = await store.recentRuns(
    loaded.assessmentId,
    new Date(now - 24 * 3600 * 1000).toISOString(),
  );
  const failedToday = recent.filter((r) => r.status === 'failed' || r.status === 'blocked').length;
  if (failedToday >= MAX_FAILED_TRIES_PER_DAY) {
    return fallback(input, false);
  }
  const last = recent[0];
  if (last && last.status !== 'completed') {
    const waited = (now - Date.parse(last.created_at)) / 1000;
    if (waited < RETRY_COOLDOWN_SECONDS) {
      return fallback(input, true, Math.ceil(RETRY_COOLDOWN_SECONDS - waited));
    }
  }

  const runId = await store.startRun({
    childId,
    assessmentId: loaded.assessmentId,
    provider: 'anthropic',
    model: config.model,
    promptVersion: config.promptVersion,
  });

  let output: SummaryOutput;
  let usage: TokenUsage | undefined;
  try {
    const result = await generate(
      { schema: summaryOutputSchema, system: SUMMARY_SYSTEM_PROMPT, input },
      { model: config.model },
    );
    output = result.output;
    usage = result.usage;
  } catch (err) {
    const kind = err instanceof AiFailure ? err.kind : 'provider_error';
    // Kind and run only: no prompt, output, provider message or child details.
    logger.warn({ runId, kind }, 'ai summary failed');
    await store.finishRun(runId, {
      status: 'failed',
      errorCode: kind,
      usage: err instanceof AiFailure ? err.usage : undefined,
    });
    // The parent still gets the pre-written wording for the activities they
    // already have; the app shows it with a calm "try again" option.
    const canRetry = TRANSIENT.has(kind) && failedToday + 1 < MAX_FAILED_TRIES_PER_DAY;
    return fallback(input, canRetry, canRetry ? RETRY_COOLDOWN_SECONDS : undefined);
  }

  const verdict = checkSummary(input, output);
  if (!verdict.ok) {
    logger.warn({ runId, reason: verdict.reason }, 'ai summary blocked');
    await store.finishRun(runId, {
      status: 'blocked',
      errorCode: verdict.reason,
      usage,
    });
    return fallback(input, false);
  }

  await store.finishRun(runId, { status: 'completed', output, usage });
  return { ...output, ...aiMeta(runId) };
}

function aiMeta(runId: string) {
  return {
    source: 'ai' as const,
    disclaimer: DISCLAIMER,
    run_id: runId,
    retryable: false,
    retry_after_seconds: null,
  };
}

function fallback(input: SummaryInput, retryable: boolean, after?: number): SummaryResponse {
  return {
    ...fallbackSummary(input),
    source: 'fallback',
    disclaimer: DISCLAIMER,
    run_id: null,
    retryable,
    retry_after_seconds: retryable ? (after ?? RETRY_COOLDOWN_SECONDS) : null,
  };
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
