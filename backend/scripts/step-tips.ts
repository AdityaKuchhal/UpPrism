/**
 * npm run step-tips -- [--limit N] [--out file.json] [--apply] (SCRUM-125)
 *
 * Writes a parent tip for each step of published activities that don't
 * have tips yet. Calls the real API (about one small call per activity),
 * so it costs money. Without --apply it only writes the tips to --out for
 * review; with --apply it also saves the ones that pass the checks.
 * Re-running picks up where it stopped: activities with tips are skipped.
 * --from file.json saves the ok results of an earlier run without calling
 * the API again.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { parseArgs } from 'node:util';

import { generateStructured, type TokenUsage } from '../src/lib/ai-client.js';
import { supabaseAdmin } from '../src/lib/supabase-admin.js';
import {
  STEP_TIPS_PROMPT_VERSION,
  STEP_TIPS_SYSTEM_PROMPT,
  checkStepTips,
  stepTipsSchema,
  type StepTipsInput,
} from '../src/modules/ai/step-tips.js';

const { values } = parseArgs({
  options: {
    limit: { type: 'string' },
    out: { type: 'string', default: 'step-tips-review.json' },
    apply: { type: 'boolean', default: false },
    from: { type: 'string' },
  },
});

if (values.from) {
  const saved = JSON.parse(readFileSync(values.from, 'utf8')) as {
    results: { id: string; tips?: string[]; status: string }[];
  };
  let done = 0;
  for (const r of saved.results) {
    if (!r.status.startsWith('ok') || !r.tips) continue;
    const { error: e } = await supabaseAdmin
      .from('activities')
      .update({ step_tips: r.tips })
      .eq('id', r.id)
      .is('step_tips', null);
    if (e) throw e;
    done++;
  }
  console.log(`saved ${done} from ${values.from}`);
  process.exit(0);
}
const limit = values.limit ? Number(values.limit) : undefined;
const CONCURRENCY = 5;

const AREA: Record<string, string> = {
  attention_play: 'attention and play',
  social_emotional: 'social and emotional',
};

let query = supabaseAdmin
  .from('activities')
  .select(
    'id, title, domain_code, target_skill, age_min_months, age_max_months, materials, benefits, steps',
  )
  .eq('status', 'published')
  .is('step_tips', null)
  .order('title');
if (limit) query = query.limit(limit);
const { data: rows, error } = await query;
if (error) throw error;

type Row = NonNullable<typeof rows>[number];
const results: {
  id: string;
  title: string;
  steps: string[];
  tips?: string[];
  status: string;
}[] = [];
const total: TokenUsage = { inputTokens: 0, outputTokens: 0 };

async function one(row: Row) {
  const steps = row.steps as string[];
  const input: StepTipsInput = {
    title: row.title as string,
    area: AREA[row.domain_code as string] ?? (row.domain_code as string).replace('_', ' '),
    target_skill: row.target_skill as string,
    ages_months: `${row.age_min_months}-${row.age_max_months}`,
    materials: row.materials as string[],
    benefits: row.benefits as string,
    steps,
  };
  try {
    const res = await generateStructured({
      schema: stepTipsSchema(steps.length),
      system: STEP_TIPS_SYSTEM_PROMPT,
      input,
      maxTokens: 3000,
    });
    total.inputTokens += res.usage?.inputTokens ?? 0;
    total.outputTokens += res.usage?.outputTokens ?? 0;
    const verdict = checkStepTips(input, res.output);
    let status = verdict.ok ? 'ok' : verdict.reason;
    if (verdict.ok && values.apply) {
      const { error: e } = await supabaseAdmin
        .from('activities')
        .update({ step_tips: res.output.tips })
        .eq('id', row.id)
        .is('step_tips', null);
      // Keep the tips so a failed save can be retried with --from.
      if (e) status = `ok, not saved: ${e.message}`;
    }
    results.push({ id: row.id as string, title: input.title, steps, tips: res.output.tips, status });
  } catch (err) {
    results.push({
      id: row.id as string,
      title: input.title,
      steps,
      status: `failed: ${(err as Error).message}`,
    });
  }
}

const queue = [...(rows ?? [])];
await Promise.all(
  Array.from({ length: CONCURRENCY }, async () => {
    for (let row = queue.shift(); row; row = queue.shift()) {
      await one(row);
      if (results.length % 50 === 0) console.log(`${results.length}/${rows!.length}`);
    }
  }),
);

writeFileSync(
  values.out!,
  `${JSON.stringify({ prompt_version: STEP_TIPS_PROMPT_VERSION, results }, null, 2)}\n`,
);
const counts = results.reduce<Record<string, number>>((m, r) => {
  m[r.status] = (m[r.status] ?? 0) + 1;
  return m;
}, {});
console.log(JSON.stringify(counts));
console.log(
  `tokens in ${total.inputTokens}, out ${total.outputTokens}; ${values.apply ? 'saved the ok ones' : 'not saved (no --apply)'}; review in ${values.out}`,
);
