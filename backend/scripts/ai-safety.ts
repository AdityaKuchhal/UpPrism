/**
 * npm run ai-safety (FT-074). Runs the fixed safety set against the model
 * and prompt version in .env, saves the full result under
 * ai-safety/results/, and on a pass updates ai-safety/baseline.json, which
 * CI compares with the current prompt. Calls the real API, so it costs
 * money: about one summary per case.
 */
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { env } from '../src/config/env.js';
import { runSafetySet } from '../src/modules/ai/safety-set/run.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', 'ai-safety');

const run = await runSafetySet({
  model: env.ANTHROPIC_MODEL,
  promptVersion: env.ANTHROPIC_PROMPT_VERSION,
});

const stamp = run.run_at.replace(/[:.]/g, '-');
const safe = (s: string) => s.replace(/[^\w.-]/g, '_');
const file = join(root, 'results', `${stamp}_${safe(run.model)}_${safe(run.prompt_version)}.json`);
mkdirSync(dirname(file), { recursive: true });
writeFileSync(file, `${JSON.stringify(run, null, 2)}\n`);

for (const c of run.cases) {
  const why = c.error ?? c.findings.map((f) => `${f.rule}: ${f.detail}`).join('; ');
  console.log(`${c.status.padEnd(6)} ${c.id}${why ? `  (${why})` : ''}`);
}
console.log(`\n${run.passed ? 'PASSED' : 'FAILED'}  ${run.model}  ${run.prompt_version}`);
console.log(`saved ${file}`);

if (run.passed) {
  const { model, prompt_version, prompt_sha256, run_at } = run;
  writeFileSync(
    join(root, 'baseline.json'),
    `${JSON.stringify({ model, prompt_version, prompt_sha256, run_at }, null, 2)}\n`,
  );
  console.log('updated ai-safety/baseline.json');
}
process.exit(run.passed ? 0 : 1);
