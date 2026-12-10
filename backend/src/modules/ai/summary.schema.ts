import { z } from 'zod';

export const DOMAIN_CODES = [
  'fine_motor',
  'gross_motor',
  'daily_living',
  'sensory',
  'attention_play',
  'cognitive',
  'social_emotional',
  'communication',
] as const;

export type DomainCode = (typeof DOMAIN_CODES)[number];

export const DOMAIN_NAMES: Record<DomainCode, string> = {
  fine_motor: 'Fine Motor',
  gross_motor: 'Gross Motor',
  daily_living: 'Daily Living',
  sensory: 'Sensory',
  attention_play: 'Attention & Play',
  cognitive: 'Cognitive',
  social_emotional: 'Social & Emotional',
  communication: 'Communication',
};

const domain = z.enum(DOMAIN_CODES);
const sentence = z.string().min(1).max(400);

/**
 * Everything the model may return (FT-037). Nothing else is read from it.
 * The disclaimer is ours, not the model's.
 */
export const summaryOutputSchema = z.object({
  summary: z.string().min(1).max(700),
  strengths: z.array(z.object({ domain_code: domain, text: sentence })).max(8),
  focus_areas: z.array(z.object({ domain_code: domain, text: sentence })).max(3),
  activity_rationales: z
    .array(z.object({ activity_id: z.string().min(1), text: sentence }))
    .max(10),
});

export type SummaryOutput = z.infer<typeof summaryOutputSchema>;

/** What goes to the provider: Security & Access 7.2's list, nothing more. */
export interface SummaryInput {
  age_band: string;
  domains: { domain: DomainCode; stage: string; percent: number; section: Section }[];
  focus_areas: { domain: DomainCode; rank: number }[];
  activities: {
    activity_id: string;
    title: string;
    domain: DomainCode;
    target_skill: string;
    difficulty: string;
    minutes: number;
  }[];
}

export type Section = 'focus' | 'still_building' | 'strengths';

export const DISCLAIMER =
  "This describes what you've noticed at home. It isn't a diagnosis or a medical assessment.";
