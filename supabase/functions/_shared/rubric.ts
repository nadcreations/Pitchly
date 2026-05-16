export const RUBRIC_VERSION = "htc.v1";

export interface Dimension { key: string; label: string; weight: number; /** 0–1; weights across DIMENSIONS must sum to 1.0 */ }

export const DIMENSIONS = [
  { key: "rapport",   label: "Rapport & Frame Control",       weight: 0.15 },
  { key: "discovery", label: "Discovery Depth",               weight: 0.25 },
  { key: "fit",       label: "Pitch–Need Fit",                weight: 0.15 },
  { key: "objection", label: "Objection Handling",            weight: 0.20 },
  { key: "closing",   label: "Closing & Next-Step Control",   weight: 0.20 },
  { key: "composure", label: "Composure & Tonality",          weight: 0.05 },
] as const satisfies readonly Dimension[];

export function weightedOverall(scores: Record<string, number>): number {
  let total = 0;
  for (const d of DIMENSIONS) total += (scores[d.key] ?? 0) * d.weight;
  const result = Math.round(total);
  return Number.isFinite(result) ? result : 0;
}

// Callers must pass a finite 0–100 score (weightedOverall guarantees this; scorecard validation clamps upstream).
export function letterBand(overall: number): "A" | "B" | "C" | "D" | "F" {
  if (overall >= 90) return "A";
  if (overall >= 80) return "B";
  if (overall >= 70) return "C";
  if (overall >= 60) return "D";
  return "F";
}
