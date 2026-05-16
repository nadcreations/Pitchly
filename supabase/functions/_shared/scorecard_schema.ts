import { DIMENSIONS, weightedOverall, letterBand } from "./rubric.ts";
import type { Scorecard } from "./types.ts";

export type ValidationResult =
  | { ok: true; value: Scorecard }
  | { ok: false; error: string };

const isStr = (v: unknown) => typeof v === "string" && v.length > 0;
const isNum = (v: unknown) => typeof v === "number" && Number.isFinite(v);

export function validateScorecard(raw: unknown): ValidationResult {
  if (typeof raw !== "object" || raw === null) return { ok: false, error: "not an object" };
  const o = raw as Record<string, unknown>;

  if (!Array.isArray(o.dimensions) || o.dimensions.length !== DIMENSIONS.length)
    return { ok: false, error: `dimensions must have ${DIMENSIONS.length} entries` };

  const scores: Record<string, number> = {};
  for (let i = 0; i < DIMENSIONS.length; i++) {
    const d = o.dimensions[i] as Record<string, unknown>;
    const expected = DIMENSIONS[i];
    if (d?.key !== expected.key) return { ok: false, error: `dimension ${i} key must be ${expected.key}` };
    if (!isNum(d.score) || (d.score as number) < 0 || (d.score as number) > 100)
      return { ok: false, error: `dimension ${expected.key} score out of range` };
    if (!isStr(d.evidence_quote) || !isNum(d.ts_ms))
      return { ok: false, error: `dimension ${expected.key} missing evidence/ts_ms` };
    scores[expected.key] = d.score as number;
  }

  if (!Array.isArray(o.strengths) || o.strengths.length < 2 || !o.strengths.every(isStr))
    return { ok: false, error: "need >=2 string strengths" };
  if (!Array.isArray(o.gaps) || o.gaps.length < 2 || !o.gaps.every(isStr))
    return { ok: false, error: "need >=2 string gaps" };
  if (!Array.isArray(o.better_lines) || o.better_lines.length < 2)
    return { ok: false, error: "need >=2 better_lines" };
  for (const b of o.better_lines as Record<string, unknown>[]) {
    if (!isNum(b.ts_ms) || !isStr(b.you_said) || !isStr(b.suggested) || !isStr(b.why))
      return { ok: false, error: "malformed better_line" };
  }
  if (!isStr(o.summary)) return { ok: false, error: "summary required" };

  const overall = weightedOverall(scores);
  const letter = letterBand(overall);
  return {
    ok: true,
    value: {
      overall, letter,
      dimensions: o.dimensions as Scorecard["dimensions"],
      strengths: o.strengths as string[],
      gaps: o.gaps as string[],
      better_lines: o.better_lines as Scorecard["better_lines"],
      summary: o.summary as string,
    },
  };
}
