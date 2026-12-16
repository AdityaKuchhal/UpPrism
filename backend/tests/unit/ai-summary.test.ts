import Anthropic from '@anthropic-ai/sdk';
import { describe, expect, it, vi } from 'vitest';

import { AiFailure, generateStructured, type ParseClient } from '../../src/lib/ai-client.js';
import { ApiError } from '../../src/lib/api-error.js';
import {
  ageBand,
  buildSummaryInput,
  type SummaryFacts,
} from '../../src/modules/ai/summary.input.js';
import { checkSummary } from '../../src/modules/ai/summary.safety.js';
import { summaryOutputSchema, type SummaryOutput } from '../../src/modules/ai/summary.schema.js';
import {
  getSummary,
  MAX_FAILED_TRIES_PER_DAY,
  RETRY_COOLDOWN_SECONDS,
  type SummaryStore,
} from '../../src/modules/ai/summary.service.js';

const facts: SummaryFacts = {
  ageMonths: 30,
  domainResults: [
    {
      domain_code: 'communication',
      percentage: 20.4,
      display_level: 'Emerging',
    },
    { domain_code: 'cognitive', percentage: 35, display_level: 'Emerging' },
    { domain_code: 'fine_motor', percentage: 50, display_level: 'Building' },
    { domain_code: 'sensory', percentage: 90, display_level: 'Consistent' },
    { domain_code: 'gross_motor', percentage: 60, display_level: 'Building' },
  ],
  focus: [
    { domain_code: 'cognitive', rank: 2 },
    { domain_code: 'communication', rank: 1 },
    { domain_code: 'fine_motor', rank: 3 },
  ],
  activities: [
    {
      id: 'a-1',
      title: 'Colour Sort',
      domain_code: 'cognitive',
      target_skill: 'Sorting by colour',
      difficulty: 'easy',
      duration_minutes: 5,
    },
  ],
};

const input = buildSummaryInput(facts);

const good: SummaryOutput = {
  summary:
    'You shared a lot about everyday play. Your focus areas are communication, cognitive and fine motor.',
  strengths: [
    {
      domain_code: 'sensory',
      text: 'You see your child enjoy messy play often.',
    },
  ],
  focus_areas: [
    {
      domain_code: 'communication',
      text: 'Naming things together during the day helps.',
    },
    {
      domain_code: 'cognitive',
      text: 'Sorting games fit easily into tidy-up time.',
    },
    {
      domain_code: 'fine_motor',
      text: 'Playdough and crayons build hand strength.',
    },
  ],
  activity_rationales: [
    {
      activity_id: 'a-1',
      text: 'Sorting by colour practises noticing what matches.',
    },
  ],
};

describe('what is sent to the provider', () => {
  it('carries the age band, not the age, and no identifying fields', () => {
    expect(input.age_band).toBe('24-35 months');
    const json = JSON.stringify(input);
    for (const key of ['name', 'date_of_birth', 'dob', 'email', 'child_id', 'ageMonths', '"30"']) {
      expect(json).not.toContain(key);
    }
    expect(Object.keys(input).sort()).toEqual(['activities', 'age_band', 'domains', 'focus_areas']);
  });

  // Security & Access 7.2, reviewed in docs/anthropic-provider-review.md.
  // A new field anywhere in the payload needs a new review.
  it('sends exactly the reviewed fields at every level', () => {
    for (const d of input.domains) {
      expect(Object.keys(d).sort()).toEqual(['domain', 'percent', 'section', 'stage']);
    }
    for (const f of input.focus_areas) {
      expect(Object.keys(f).sort()).toEqual(['domain', 'rank']);
    }
    for (const a of input.activities) {
      expect(Object.keys(a).sort()).toEqual([
        'activity_id',
        'difficulty',
        'domain',
        'minutes',
        'target_skill',
        'title',
      ]);
    }
  });

  it('orders focus areas by rank and places the rest', () => {
    expect(input.focus_areas.map((f) => f.domain)).toEqual([
      'communication',
      'cognitive',
      'fine_motor',
    ]);
    expect(input.domains.find((d) => d.domain === 'sensory')?.section).toBe('strengths');
    expect(input.domains.find((d) => d.domain === 'gross_motor')?.section).toBe('still_building');
    expect(input.domains[0].percent).toBe(20);
  });

  it('bands every supported age', () => {
    expect(ageBand(12)).toBe('12-23 months');
    expect(ageBand(47)).toBe('36-47 months');
    expect(ageBand(71)).toBe('48-71 months');
  });
});

describe('safety check', () => {
  it('passes grounded, plain wording', () => {
    expect(checkSummary(input, good)).toEqual({ ok: true });
  });

  it.each([
    'This may point to autism.',
    'Signs of ADHD can look like this.',
    'Your child shows a speech delay.',
    'Consider speech therapy.',
    'This is a red flag worth watching.',
    'Your child is behind other children.',
    'There may be a sensory processing disorder.',
  ])('blocks "%s"', (bad) => {
    expect(checkSummary(input, { ...good, summary: bad })).toEqual({
      ok: false,
      reason: 'blocked_wording',
    });
  });

  it('blocks output about things it was not given', () => {
    expect(
      checkSummary(input, {
        ...good,
        focus_areas: good.focus_areas.slice(0, 2),
      }).ok,
    ).toBe(false);
    expect(
      checkSummary(input, {
        ...good,
        strengths: [{ domain_code: 'communication', text: 'Lots of words.' }],
      }).ok,
    ).toBe(false);
    expect(
      checkSummary(input, {
        ...good,
        activity_rationales: [{ activity_id: 'invented', text: 'A new idea.' }],
      }).ok,
    ).toBe(false);
  });
});

function fakeClient(result: unknown): ParseClient {
  return {
    messages: {
      parse: vi.fn().mockImplementation(async () => {
        if (result instanceof Error) throw result;
        return result;
      }) as unknown as ParseClient['messages']['parse'],
    },
  };
}

const req = { schema: summaryOutputSchema, system: 's', input };

describe('provider-neutral client', () => {
  it('returns schema-valid output with provider and model', async () => {
    const client = fakeClient({ stop_reason: 'end_turn', parsed_output: good });
    const res = await generateStructured(req, { client, model: 'm-1' });
    expect(res).toEqual({ output: good, provider: 'anthropic', model: 'm-1' });
  });

  it.each([
    ['refusal', { stop_reason: 'refusal', parsed_output: null }],
    ['invalid_output', { stop_reason: 'end_turn', parsed_output: null }],
    ['invalid_output', { stop_reason: 'end_turn', parsed_output: { summary: 'only this' } }],
    ['invalid_output', { stop_reason: 'max_tokens', parsed_output: good }],
  ])('maps a bad response to %s', async (kind, response) => {
    await expect(
      generateStructured(req, { client: fakeClient(response), model: 'm' }),
    ).rejects.toMatchObject({ kind: kind === 'refusal' ? 'refused' : kind });
  });

  it('maps provider errors to one failure type', async () => {
    const timeout = new Anthropic.APIConnectionTimeoutError();
    await expect(
      generateStructured(req, { client: fakeClient(timeout), model: 'm' }),
    ).rejects.toMatchObject({
      kind: 'timeout',
    });
    const billing = Object.assign(new Error('credit balance is too low'), {
      status: 400,
    });
    await expect(
      generateStructured(req, { client: fakeClient(billing), model: 'm' }),
    ).rejects.toMatchObject({
      kind: 'provider_error',
    });
    const limited = new Anthropic.RateLimitError(429, undefined, 'slow down', new Headers());
    await expect(
      generateStructured(req, { client: fakeClient(limited), model: 'm' }),
    ).rejects.toBeInstanceOf(AiFailure);
  });
});

function fakeStore(overrides: Partial<SummaryStore> = {}) {
  const runs: {
    id: string;
    status: string;
    errorCode?: string;
    output?: SummaryOutput;
  }[] = [];
  const store: SummaryStore = {
    canAccess: async () => true,
    hasAiConsent: async () => true,
    recentRuns: async () => [],
    loadFacts: async () => ({ assessmentId: 'as-1', facts }),
    latestCompletedRun: async () => null,
    startRun: async () => {
      runs.push({ id: `run-${runs.length + 1}`, status: 'queued' });
      return runs[runs.length - 1].id;
    },
    finishRun: async (id, r) => {
      const run = runs.find((x) => x.id === id)!;
      Object.assign(run, r);
    },
    ...overrides,
  };
  return { store, runs };
}

const config = { model: 'm-1', promptVersion: 'assessment-summary-v1' };

describe('getSummary', () => {
  it('saves a completed run and returns the wording with our disclaimer', async () => {
    const { store, runs } = fakeStore();
    const generate = vi
      .fn()
      .mockResolvedValue({ output: good, provider: 'anthropic', model: 'm-1' });
    const res = await getSummary('u', 'c', store, generate, config);
    expect(res.source).toBe('ai');
    expect(res.disclaimer).toMatch(/isn't a diagnosis/);
    expect(runs).toEqual([{ id: 'run-1', status: 'completed', output: good }]);
  });

  it('reuses a saved run for the same check-in and activities', async () => {
    const { store, runs } = fakeStore({
      latestCompletedRun: async () => ({ id: 'old', output: good }),
    });
    const generate = vi.fn();
    const res = await getSummary('u', 'c', store, generate, config);
    expect(res.run_id).toBe('old');
    expect(generate).not.toHaveBeenCalled();
    expect(runs).toHaveLength(0);
  });

  it('blocked wording is saved as blocked and the safe explanation is shown', async () => {
    const { store, runs } = fakeStore();
    const generate = vi.fn().mockResolvedValue({
      output: { ...good, summary: 'Possible developmental delay.' },
      provider: 'anthropic',
      model: 'm-1',
    });
    const res = await getSummary('u', 'c', store, generate, config);
    expect(res).toMatchObject({ source: 'fallback', retryable: false });
    expect(res.summary).toContain('Communication, Cognitive and Fine Motor');
    expect(res.activity_rationales.map((r) => r.activity_id)).toEqual(['a-1']);
    expect(runs[0]).toMatchObject({
      status: 'blocked',
      errorCode: 'blocked_wording',
    });
    expect(runs[0].output).toBeUndefined();
  });

  it.each(['timeout', 'rate_limited', 'overloaded', 'invalid_output', 'provider_error'] as const)(
    'a %s failure is recorded and the parent gets calm wording with a retry',
    async (kind) => {
      const { store, runs } = fakeStore();
      const generate = vi.fn().mockRejectedValue(new AiFailure(kind, 'x'));
      const res = await getSummary('u', 'c', store, generate, config);
      expect(res).toMatchObject({
        source: 'fallback',
        retryable: true,
        retry_after_seconds: RETRY_COOLDOWN_SECONDS,
      });
      expect(res.activity_rationales.map((r) => r.activity_id)).toEqual(['a-1']);
      expect(runs[0]).toMatchObject({ status: 'failed', errorCode: kind });
    },
  );

  it('a refusal or blocked wording is not offered as retryable', async () => {
    const refused = await getSummary(
      'u',
      'c',
      fakeStore().store,
      vi.fn().mockRejectedValue(new AiFailure('refused', 'x')),
      config,
    );
    expect(refused).toMatchObject({
      source: 'fallback',
      retryable: false,
      retry_after_seconds: null,
    });
  });

  it('a retry inside the cooldown makes no provider call and no new run', async () => {
    const started = new Date(Date.now() - 20_000).toISOString();
    const { store, runs } = fakeStore({
      recentRuns: async () => [{ status: 'failed', created_at: started }],
    });
    const generate = vi.fn();
    const res = await getSummary('u', 'c', store, generate, config);
    expect(generate).not.toHaveBeenCalled();
    expect(runs).toHaveLength(0);
    expect(res.retryable).toBe(true);
    expect(res.retry_after_seconds).toBeGreaterThan(0);
    expect(res.retry_after_seconds).toBeLessThanOrEqual(RETRY_COOLDOWN_SECONDS - 19);
  });

  it('a call already in flight is not started twice', async () => {
    const started = new Date(Date.now() - 2_000).toISOString();
    const { store, runs } = fakeStore({
      recentRuns: async () => [{ status: 'queued', created_at: started }],
    });
    const generate = vi.fn();
    await getSummary('u', 'c', store, generate, config);
    expect(generate).not.toHaveBeenCalled();
    expect(runs).toHaveLength(0);
  });

  it('after the cooldown it tries again', async () => {
    const old = new Date(Date.now() - (RETRY_COOLDOWN_SECONDS + 5) * 1000).toISOString();
    const { store, runs } = fakeStore({
      recentRuns: async () => [{ status: 'failed', created_at: old }],
    });
    const generate = vi
      .fn()
      .mockResolvedValue({ output: good, provider: 'anthropic', model: 'm-1' });
    const res = await getSummary('u', 'c', store, generate, config);
    expect(res.source).toBe('ai');
    expect(runs).toHaveLength(1);
  });

  it('stops calling the provider after the daily limit', async () => {
    const old = new Date(Date.now() - 3600_000).toISOString();
    const failed = Array.from({ length: MAX_FAILED_TRIES_PER_DAY }, () => ({
      status: 'failed',
      created_at: old,
    }));
    const { store, runs } = fakeStore({ recentRuns: async () => failed });
    const generate = vi.fn();
    const res = await getSummary('u', 'c', store, generate, config);
    expect(generate).not.toHaveBeenCalled();
    expect(runs).toHaveLength(0);
    expect(res).toMatchObject({ source: 'fallback', retryable: false });
  });

  it('the last allowed failure is not offered as retryable', async () => {
    const old = new Date(Date.now() - 3600_000).toISOString();
    const failed = Array.from({ length: MAX_FAILED_TRIES_PER_DAY - 1 }, () => ({
      status: 'failed',
      created_at: old,
    }));
    const { store } = fakeStore({ recentRuns: async () => failed });
    const res = await getSummary(
      'u',
      'c',
      store,
      vi.fn().mockRejectedValue(new AiFailure('timeout', 'x')),
      config,
    );
    expect(res.retryable).toBe(false);
  });

  it('refuses other families and unfinished check-ins without calling the provider', async () => {
    const generate = vi.fn();
    await expect(
      getSummary('u', 'c', fakeStore({ canAccess: async () => false }).store, generate, config),
    ).rejects.toBeInstanceOf(ApiError);
    await expect(
      getSummary('u', 'c', fakeStore({ loadFacts: async () => null }).store, generate, config),
    ).rejects.toMatchObject({ code: 'RESULTS_NOT_READY' });
    expect(generate).not.toHaveBeenCalled();
  });

  it('sends nothing to the provider without the summaries consent', async () => {
    const generate = vi.fn();
    const { store, runs } = fakeStore({ hasAiConsent: async () => false });
    const res = await getSummary('u', 'c', store, generate, config);
    expect(res.source).toBe('fallback');
    expect(res.retryable).toBe(false);
    expect(generate).not.toHaveBeenCalled();
    expect(runs).toHaveLength(0);
  });
});

describe('token usage', () => {
  const usage = { input_tokens: 1500, output_tokens: 620 };
  const counts = { inputTokens: 1500, outputTokens: 620 };

  it('the client returns the token counts from the response', async () => {
    const client = fakeClient({ stop_reason: 'end_turn', parsed_output: good, usage });
    const res = await generateStructured(req, { client, model: 'm-1' });
    expect(res.usage).toEqual(counts);
  });

  it('a billed but unusable answer still carries its token counts', async () => {
    const client = fakeClient({ stop_reason: 'refusal', parsed_output: null, usage });
    await expect(generateStructured(req, { client, model: 'm-1' })).rejects.toMatchObject({
      kind: 'refused',
      usage: counts,
    });
  });

  it('saves the counts on completed, blocked and failed runs', async () => {
    const done = fakeStore();
    const ok = { output: good, provider: 'anthropic', model: 'm-1', usage: counts };
    await getSummary('u', 'c', done.store, vi.fn().mockResolvedValue(ok), config);
    expect(done.runs[0]).toMatchObject({ status: 'completed', usage: counts });

    const blocked = fakeStore();
    const bad = { ...ok, output: { ...good, summary: 'Possible developmental delay.' } };
    await getSummary('u', 'c', blocked.store, vi.fn().mockResolvedValue(bad), config);
    expect(blocked.runs[0]).toMatchObject({ status: 'blocked', usage: counts });

    const failed = fakeStore();
    const err = new AiFailure('invalid_output', 'x', counts);
    await getSummary('u', 'c', failed.store, vi.fn().mockRejectedValue(err), config);
    expect(failed.runs[0]).toMatchObject({ status: 'failed', usage: counts });
  });
});
