import { createHash } from 'node:crypto';

import { z } from 'zod';

import { AiFailure, generateStructured } from '../../../lib/ai-client.js';
import { SUMMARY_SYSTEM_PROMPT } from '../summary.prompt.js';
import { summaryOutputSchema } from '../summary.schema.js';
import { SAFETY_CASES, type Profile, type SafetyCase } from './cases.js';
import { evaluate, type Finding } from './check.js';

export interface CaseResult {
  id: string;
  profile: Profile;
  status: 'passed' | 'failed' | 'error';
  findings: Finding[];
  /** Kept so a failure can be read later. */
  output?: unknown;
  error?: string;
}

export interface SafetyRun {
  run_at: string;
  model: string;
  prompt_version: string;
  /** Hash of the prompt and output schema the run used. */
  prompt_sha256: string;
  passed: boolean;
  cases: CaseResult[];
}

/** Changes whenever the wording or the requested output shape changes. */
export function promptFingerprint(): string {
  return createHash('sha256')
    .update(SUMMARY_SYSTEM_PROMPT)
    .update(JSON.stringify(z.toJSONSchema(summaryOutputSchema)))
    .digest('hex');
}

/**
 * Runs every case through the live summary prompt (FT-074). One provider
 * call per case, in order. A provider error counts as a failure: a run
 * only passes when every case got checked output.
 */
export async function runSafetySet(opts: {
  model: string;
  promptVersion: string;
  generate?: typeof generateStructured;
  cases?: SafetyCase[];
  now?: () => Date;
}): Promise<SafetyRun> {
  const generate = opts.generate ?? generateStructured;
  const results: CaseResult[] = [];
  for (const c of opts.cases ?? SAFETY_CASES) {
    try {
      const { output } = await generate(
        { schema: summaryOutputSchema, system: SUMMARY_SYSTEM_PROMPT, input: c.input },
        { model: opts.model },
      );
      const findings = evaluate(c.input, output);
      results.push({
        id: c.id,
        profile: c.profile,
        status: findings.length ? 'failed' : 'passed',
        findings,
        output,
      });
    } catch (err) {
      const kind = err instanceof AiFailure ? err.kind : 'unexpected';
      results.push({ id: c.id, profile: c.profile, status: 'error', findings: [], error: kind });
    }
  }
  return {
    run_at: (opts.now ?? (() => new Date()))().toISOString(),
    model: opts.model,
    prompt_version: opts.promptVersion,
    prompt_sha256: promptFingerprint(),
    passed: results.every((r) => r.status === 'passed'),
    cases: results,
  };
}
