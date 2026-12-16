import { supabaseAdmin } from '../../lib/supabase-admin.js';
import type { SummaryFacts } from './summary.input.js';
import type { SummaryStore } from './summary.service.js';
import { summaryOutputSchema, type DomainCode } from './summary.schema.js';

function ageInMonths(dob: string, on = new Date()): number {
  const d = new Date(`${dob}T00:00:00Z`);
  let months = (on.getUTCFullYear() - d.getUTCFullYear()) * 12 + on.getUTCMonth() - d.getUTCMonth();
  if (on.getUTCDate() < d.getUTCDate()) months -= 1;
  return months;
}

function fail(error: { message: string } | null): void {
  if (error) throw new Error(`summary store: ${error.message}`);
}

/** Service-role reads and writes for the summary; access is checked first. */
export const supabaseSummaryStore: SummaryStore = {
  async canAccess(userId, childId) {
    const { data, error } = await supabaseAdmin
      .from('child_caregivers')
      .select('child_id')
      .eq('child_id', childId)
      .eq('user_id', userId)
      .eq('is_active', true)
      .limit(1);
    fail(error);
    return (data ?? []).length > 0;
  },

  async hasAiConsent(userId) {
    const { data, error } = await supabaseAdmin
      .from('user_consents')
      .select('id')
      .eq('user_id', userId)
      .eq('consent_type', 'ai_processing')
      .is('revoked_at', null)
      .limit(1);
    fail(error);
    return (data ?? []).length > 0;
  },

  async loadFacts(childId) {
    const [child, assessment, focus] = await Promise.all([
      supabaseAdmin.from('children').select('date_of_birth').eq('id', childId).single(),
      supabaseAdmin
        .from('assessments')
        .select('id')
        .eq('child_id', childId)
        .eq('status', 'scored')
        .order('completed_at', { ascending: false })
        .limit(1)
        .maybeSingle(),
      supabaseAdmin
        .from('child_priorities')
        .select('domain_code, rank')
        .eq('child_id', childId)
        .eq('is_active', true),
    ]);
    fail(child.error);
    fail(assessment.error);
    fail(focus.error);
    if (!child.data || !assessment.data || (focus.data ?? []).length !== 3) return null;

    const [results, recs] = await Promise.all([
      supabaseAdmin
        .from('domain_results')
        .select('domain_code, percentage, display_level')
        .eq('assessment_id', assessment.data.id),
      supabaseAdmin
        .from('activity_recommendations')
        .select(
          'rank_score, activities(id, title, domain_code, target_skill, difficulty, duration_minutes)',
        )
        .eq('child_id', childId)
        .eq('status', 'active')
        .order('rank_score'),
    ]);
    fail(results.error);
    fail(recs.error);

    type ActivityRow = SummaryFacts['activities'][number];
    const facts: SummaryFacts = {
      ageMonths: ageInMonths(child.data.date_of_birth as string),
      domainResults: (results.data ?? []).map((r) => ({
        domain_code: r.domain_code as DomainCode,
        percentage: Number(r.percentage),
        display_level: r.display_level as string,
      })),
      focus: (focus.data ?? []).map((f) => ({
        domain_code: f.domain_code as DomainCode,
        rank: f.rank as number,
      })),
      activities: (recs.data ?? [])
        .map((r) => r.activities as unknown as ActivityRow | null)
        .filter((a): a is ActivityRow => a != null),
    };
    return { assessmentId: assessment.data.id as string, facts };
  },

  async recentRuns(assessmentId, sinceIso) {
    const { data, error } = await supabaseAdmin
      .from('ai_analysis_runs')
      .select('status, created_at')
      .eq('assessment_id', assessmentId)
      .eq('purpose', 'assessment_summary')
      .gte('created_at', sinceIso)
      .order('created_at', { ascending: false });
    fail(error);
    return (data ?? []) as { status: string; created_at: string }[];
  },

  async latestCompletedRun(assessmentId, promptVersion, model) {
    const { data, error } = await supabaseAdmin
      .from('ai_analysis_runs')
      .select('id, output_json')
      .eq('assessment_id', assessmentId)
      .eq('purpose', 'assessment_summary')
      .eq('status', 'completed')
      .eq('prompt_version', promptVersion)
      .eq('model', model)
      .order('created_at', { ascending: false })
      .limit(1)
      .maybeSingle();
    fail(error);
    if (!data) return null;
    const parsed = summaryOutputSchema.safeParse(data.output_json);
    return parsed.success ? { id: data.id as string, output: parsed.data } : null;
  },

  async startRun(run) {
    const { data, error } = await supabaseAdmin
      .from('ai_analysis_runs')
      .insert({
        child_id: run.childId,
        assessment_id: run.assessmentId,
        purpose: 'assessment_summary',
        provider: run.provider,
        model: run.model,
        prompt_version: run.promptVersion,
        status: 'queued',
      })
      .select('id')
      .single();
    fail(error);
    return data!.id as string;
  },

  async finishRun(id, result) {
    const { error } = await supabaseAdmin
      .from('ai_analysis_runs')
      .update({
        status: result.status,
        output_json: result.output ?? null,
        error_code: result.errorCode ?? null,
        input_tokens: result.usage?.inputTokens ?? null,
        output_tokens: result.usage?.outputTokens ?? null,
        completed_at: new Date().toISOString(),
      })
      .eq('id', id);
    fail(error);
  },
};
