import Anthropic from '@anthropic-ai/sdk';
import { zodOutputFormat } from '@anthropic-ai/sdk/helpers/zod';
import type { z } from 'zod';

import { env } from '../config/env.js';

/**
 * The one place the backend talks to an AI provider (FT-037). Feature code
 * calls `generateStructured` with a Zod schema and gets back either the
 * schema-valid output or one failure kind; it never sees the provider SDK,
 * so the provider can change here without touching feature code.
 *
 * Every provider problem (timeout, 429, overloaded, refusal, output that
 * doesn't match the schema) becomes an `AiFailure`; FT-038 builds the
 * fallback and retry on top of that.
 */

export const AI_PROVIDER = 'anthropic';

export type AiFailureKind =
  | 'timeout'
  | 'rate_limited'
  | 'overloaded'
  | 'refused'
  | 'invalid_output'
  | 'provider_error';

export class AiFailure extends Error {
  readonly kind: AiFailureKind;

  /** Set when the provider answered (and billed) but the answer was unusable. */
  readonly usage?: TokenUsage;

  constructor(kind: AiFailureKind, message: string, usage?: TokenUsage) {
    super(message);
    this.name = 'AiFailure';
    this.kind = kind;
    this.usage = usage;
  }
}

export interface StructuredRequest<S extends z.ZodType> {
  schema: S;
  system: string;
  /** Already minimized; serialized as JSON for the model. */
  input: unknown;
  maxTokens?: number;
}

export interface TokenUsage {
  inputTokens: number;
  outputTokens: number;
}

export interface StructuredResult<T> {
  output: T;
  provider: string;
  model: string;
  usage?: TokenUsage;
}

/** The minimal slice of the SDK this module uses, so tests can stand in. */
export interface ParseClient {
  messages: {
    parse: Anthropic['messages']['parse'];
  };
}

let client: ParseClient | null = null;

function defaultClient(): ParseClient {
  client ??= new Anthropic({ apiKey: env.ANTHROPIC_API_KEY, timeout: 60_000, maxRetries: 1 });
  return client;
}

export async function generateStructured<S extends z.ZodType>(
  req: StructuredRequest<S>,
  deps: { client?: ParseClient; model?: string } = {},
): Promise<StructuredResult<z.infer<S>>> {
  const model = deps.model ?? env.ANTHROPIC_MODEL;
  const api = deps.client ?? defaultClient();

  let response;
  try {
    response = await api.messages.parse({
      model,
      max_tokens: req.maxTokens ?? 4000,
      system: req.system,
      messages: [{ role: 'user', content: JSON.stringify(req.input) }],
      output_config: { format: zodOutputFormat(req.schema) },
    });
  } catch (err) {
    throw toFailure(err);
  }

  const usage: TokenUsage | undefined = response.usage
    ? { inputTokens: response.usage.input_tokens, outputTokens: response.usage.output_tokens }
    : undefined;

  if (response.stop_reason === 'refusal') {
    throw new AiFailure('refused', 'provider declined the request', usage);
  }
  if (response.stop_reason === 'max_tokens' || response.parsed_output == null) {
    throw new AiFailure('invalid_output', 'output did not match the schema', usage);
  }
  // The SDK checks the schema; check again so nothing unvalidated leaves here.
  const checked = req.schema.safeParse(response.parsed_output);
  if (!checked.success) {
    throw new AiFailure('invalid_output', 'output did not match the schema', usage);
  }
  return { output: checked.data, provider: AI_PROVIDER, model, usage };
}

function toFailure(err: unknown): AiFailure {
  if (err instanceof AiFailure) return err;
  if (err instanceof Anthropic.APIConnectionTimeoutError) {
    return new AiFailure('timeout', 'provider timed out');
  }
  if (err instanceof Anthropic.RateLimitError) {
    return new AiFailure('rate_limited', 'provider rate limited');
  }
  if (err instanceof Anthropic.APIError && (err.status === 529 || err.status === 503)) {
    return new AiFailure('overloaded', 'provider overloaded');
  }
  // Any other HTTP error from the provider (400 billing, 401, 5xx). Checked
  // by status too, so a second copy of the SDK can't turn it into a parse error.
  const status = (err as { status?: unknown } | null)?.status;
  if (err instanceof Anthropic.APIError || typeof status === 'number') {
    if (status === 429) return new AiFailure('rate_limited', 'provider rate limited');
    if (status === 529 || status === 503) return new AiFailure('overloaded', 'provider overloaded');
    return new AiFailure('provider_error', 'provider request failed');
  }
  // Parse errors from the SDK's schema helper land here.
  return new AiFailure('invalid_output', 'could not read provider output');
}
