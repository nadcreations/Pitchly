import { DIMENSIONS, weightedOverall, letterBand } from "./rubric.ts";
import type { Scorecard } from "./types.ts";

export type ValidationResult =
  | { ok: true; value: Scorecard }
  | { ok: false; error: string };

const isStr = (v: unknown): v is string => typeof v === "string" && v.length > 0;
const isNum = (v: unknown): v is number => typeof v === "number" && Number.isFinite(v);
const isObj = (v: unknown): v is Record<string, unknown> =>
  typeof v === "object" && v !== null && !Array.isArray(v);
const isTs = (v: unknown): v is number => isNum(v) && v >= 0;

const MAX_BETTER_LINES = 10;

export function validateScorecard(raw: unknown): ValidationResult {
  if (!isObj(raw)) return { ok: false, error: "not an object" };
  const o = raw;

  if (!Array.isArray(o.dimensions) || o.dimensions.length !== DIMENSIONS.length)
    return { ok: false, error: `dimensions must have ${DIMENSIONS.length} entries` };

  const scores: Record<string, number> = {};
  const dimensions: Scorecard["dimensions"] = [];
  for (let i = 0; i < DIMENSIONS.length; i++) {
    const expected = DIMENSIONS[i];
    const d = o.dimensions[i];
    if (!isObj(d)) return { ok: false, error: `dimension[${i}] (${expected.key}) not an object` };
    if (d.key !== expected.key)
      return { ok: false, error: `dimension[${i}] key must be ${expected.key}` };
    if (!isNum(d.score) || d.score < 0 || d.score > 100)
      return { ok: false, error: `dimension ${expected.key} score out of range` };
    if (!isStr(d.evidence_quote) || !isTs(d.ts_ms))
      return { ok: false, error: `dimension ${expected.key} missing evidence/ts_ms` };
    scores[expected.key] = d.score;
    // Rebuild from the canonical rubric: the LLM cannot override label/weight.
    dimensions.push({
      key: expected.key,
      label: expected.label,
      weight: expected.weight,
      score: d.score,
      evidence_quote: d.evidence_quote,
      ts_ms: d.ts_ms,
    });
  }

  if (!Array.isArray(o.strengths) || o.strengths.length < 2 || !o.strengths.every(isStr))
    return { ok: false, error: "need >=2 string strengths" };
  if (!Array.isArray(o.gaps) || o.gaps.length < 2 || !o.gaps.every(isStr))
    return { ok: false, error: "need >=2 string gaps" };
  if (!Array.isArray(o.better_lines) ||
      o.better_lines.length < 2 || o.better_lines.length > MAX_BETTER_LINES)
    return { ok: false, error: `need 2-${MAX_BETTER_LINES} better_lines` };
  const better_lines: Scorecard["better_lines"] = [];
  for (const b of o.better_lines) {
    if (!isObj(b) || !isTs(b.ts_ms) || !isStr(b.you_said) || !isStr(b.suggested) || !isStr(b.why))
      return { ok: false, error: "malformed better_line" };
    better_lines.push({ ts_ms: b.ts_ms, you_said: b.you_said, suggested: b.suggested, why: b.why });
  }
  if (!isStr(o.summary)) return { ok: false, error: "summary required" };

  const overall = weightedOverall(scores);
  return {
    ok: true,
    value: {
      overall,
      letter: letterBand(overall),
      dimensions,
      strengths: o.strengths as string[],
      gaps: o.gaps as string[],
      better_lines,
      summary: o.summary,
    },
  };
}
