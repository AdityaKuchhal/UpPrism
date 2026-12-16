# Anthropic data terms and provider review (FT-073)

Reviewed 2026-12-16 for SCRUM-107. Re-review when Anthropic's terms change, when
`ANTHROPIC_MODEL` changes, or when anything is added to the payload below.

## What we send

One call per summary, from the backend only (`backend/src/lib/ai-client.ts`). The
request carries `model`, `max_tokens`, the system prompt, the output schema and one
user message with the JSON built by `buildSummaryInput` (`backend/src/modules/ai/summary.input.ts`).
No `metadata.user_id` or other identifiers.

| Field | Example | Notes |
| --- | --- | --- |
| `age_band` | `24-35 months` | Band only, never the age or birth date |
| `domains[]` | `domain`, `stage`, `percent`, `section` | The eight area results |
| `focus_areas[]` | `domain`, `rank` | The three areas the parent chose |
| `activities[]` | `activity_id`, `title`, `domain`, `target_skill`, `difficulty`, `minutes` | Catalogue rows, the same for every family |

Never sent: child name, date of birth, gender, parent email or name, user, child or
assessment ids, auth tokens, free text.

This matches Security and Access v2.0 section 7.2. Two tests hold it there:
`backend/tests/unit/ai-summary.test.ts` checks the top-level keys and that no
identifying field appears, and checks the exact keys at every level, so any new
field fails CI until it is reviewed.

What we keep: `ai_analysis_runs` stores the run (child, assessment, model, prompt
version, status) and the validated output. The prompt is not stored. Failures log
the run id and kind only.

## Anthropic's terms (as published, read 2026-12-16)

- **Training.** Inputs and outputs from commercial products, the API included, are
  not used to train models by default. It changes only if we opt in, for example by
  sending feedback or bug reports with the data.
- **Retention.** Without a zero data retention (ZDR) agreement, API inputs and
  outputs are deleted from Anthropic's backend within 30 days.
- **Longer retention.** If automated trust and safety flags a request, inputs and
  outputs can be kept for up to 2 years and classification scores for up to 7.
  Data can also be kept where the law requires it. Feedback submissions are kept
  for 5 years.
- **ZDR.** Available per organization on request through Anthropic sales. The
  Messages API, which is all we use, is eligible. The Files API and batch
  processing are not, and we use neither.
- **Covered Models.** Claude Mythos 5.x and Fable 5.x require 30-day retention and
  are not available under ZDR. We use `claude-haiku-5-5`, which is not a Covered
  Model. Moving to one would mean 30-day retention regardless of ZDR.
- **Usage Policy.** The extra rules for products serving minors (anyone under 18)
  apply when minors interact with the product. UpPrism's users are parents, so they
  don't apply as long as accounts are for adults only.

Sources:
- https://platform.claude.com/docs/en/manage-claude/api-and-data-retention
- https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-personal-data
- https://privacy.claude.com/en/articles/7996868-is-my-data-used-for-model-training
- https://www.anthropic.com/legal/aup

## Outcome

The data we send matches section 7.2, and none of it identifies a family. We use
Anthropic's default terms: it is deleted within 30 days and is not used for training.
We accepted the 30-day retention rather than requesting ZDR.

| # | Item | Status |
| --- | --- | --- |
| 1 | 30-day default retention. ZDR would bring it to none for the Messages API. | Accepted risk (decided 2026-12-16). The payload has no identifiers, so we stay on the default 30 days and don't request ZDR. Revisit if the payload ever needs something identifying. |
| 2 | Flagged requests can be kept up to 2 years. | Accepted risk. Content is non-identifying and the prompt asks for supportive, non-clinical wording, so flags are unlikely. |
| 3 | Feedback with data is kept 5 years and can be used for training. | Rule: never send Console feedback or bug reports with production data. |
| 4 | A Covered Model would force 30-day retention and rule out ZDR. | Rule: re-run this review before changing `ANTHROPIC_MODEL`. The AI safety set's baseline check already flags model changes in CI. |
| 5 | Minors guidance applies if children use the app directly. | Confirm the Terms say accounts are for adults 18+ (RL-002). |
| 6 | The Anthropic org and its billing belong to a company account set up outside the repo. | Confirm the org is on Anthropic's commercial terms and keep the API key only in backend secrets (already the case). |

## For the privacy policy (RL-002)

Suggested wording for the AI section:

> We use Anthropic's Claude to write the plain-language summary of your check-in.
> We send only your child's age range, the results for each skill area, the focus
> areas you chose and the activities picked for you. We never send your child's
> name, date of birth, your email or anything else that identifies your family.
> Anthropic does not use this data to train its models and deletes it within 30
> days. In rare cases, if its automated safety systems flag a request, Anthropic
> may keep it for up to 2 years to review it.

The wording reflects the accepted 30-day retention. If we ever turn on ZDR, replace
the last two sentences with "Anthropic does not keep this data or use it to train
its models."
