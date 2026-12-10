import type { DomainCode, Section, SummaryInput } from './summary.schema.js';

/** Raw facts the service loads; the child's name and birth date stop here. */
export interface SummaryFacts {
  ageMonths: number;
  domainResults: { domain_code: DomainCode; percentage: number; display_level: string }[];
  focus: { domain_code: DomainCode; rank: number }[];
  activities: {
    id: string;
    title: string;
    domain_code: DomainCode;
    target_skill: string;
    difficulty: string;
    duration_minutes: number;
  }[];
}

// The question bank's age bands; only the band leaves the server.
const BANDS: [number, number][] = [
  [12, 23],
  [24, 35],
  [36, 47],
  [48, 71],
];

export function ageBand(months: number): string {
  const band = BANDS.find(([lo, hi]) => months >= lo && months <= hi);
  if (band) return `${band[0]}-${band[1]} months`;
  return months < 12 ? 'under 12 months' : 'over 71 months';
}

export function sectionOf(
  domain: DomainCode,
  level: string,
  focus: ReadonlySet<DomainCode>,
): Section {
  if (focus.has(domain)) return 'focus';
  return level === 'Consistent' ? 'strengths' : 'still_building';
}

/**
 * Builds exactly what the provider sees (Security & Access 7.2): age band,
 * domain results, chosen focus areas and activity metadata. Explicit
 * fields only, so nothing new can slip in by spreading a row.
 */
export function buildSummaryInput(facts: SummaryFacts): SummaryInput {
  const focus = new Set(facts.focus.map((f) => f.domain_code));
  return {
    age_band: ageBand(facts.ageMonths),
    domains: facts.domainResults.map((d) => ({
      domain: d.domain_code,
      stage: d.display_level,
      percent: Math.round(d.percentage),
      section: sectionOf(d.domain_code, d.display_level, focus),
    })),
    focus_areas: [...facts.focus]
      .sort((a, b) => a.rank - b.rank)
      .map((f) => ({ domain: f.domain_code, rank: f.rank })),
    activities: facts.activities.map((a) => ({
      activity_id: a.id,
      title: a.title,
      domain: a.domain_code,
      target_skill: a.target_skill,
      difficulty: a.difficulty,
      minutes: a.duration_minutes,
    })),
  };
}
