import { buildScoringPrompt, type ClaudeClient } from "./claude.ts";
import { validateScorecard } from "./scorecard_schema.ts";
import { RUBRIC_VERSION } from "./rubric.ts";
import type { DbPort } from "./ports.ts";
import type { SessionStatus } from "./types.ts";

const MIN_USER_TURNS = 2;

export interface ScoreDeps { db: DbPort; claude: ClaudeClient; sessionId: string; }

function parse(raw: string): unknown | null {
  try { return JSON.parse(raw.trim().replace(/^```json?|```$/g, "")); } catch { return null; }
}

export async function scoreSessionCore(d: ScoreDeps): Promise<{ status: SessionStatus }> {
  const s = await d.db.getSession(d.sessionId);
  if (!s) return { status: "failed" };
  if (s.status === "scored") return { status: "scored" };          // idempotent
  if (s.status === "abandoned" || s.status === "failed") return { status: s.status };

  const userTurns = s.turns.filter((t) => t.role === "user").length;
  if (userTurns < MIN_USER_TURNS) {
    await d.db.setSessionStatus(s.id, "abandoned");
    return { status: "abandoned" };
  }

  const { system, user } = buildScoringPrompt(s.turns);
  let out = await d.claude.complete(system, user);
  let v = parse(out) === null ? { ok: false as const, error: "bad json" } : validateScorecard(parse(out));
  if (!v.ok) {
    out = await d.claude.complete(
      system + "\nYour previous reply was invalid. Reply with ONLY the JSON object.", user);
    const p = parse(out);
    v = p === null ? { ok: false as const, error: "bad json" } : validateScorecard(p);
  }
  if (!v.ok) {
    await d.db.setSessionStatus(s.id, "failed");
    return { status: "failed" };
  }
  await d.db.saveScorecard(s.id, v.value, RUBRIC_VERSION, d.claude.modelVersion);
  await d.db.setSessionStatus(s.id, "scored");
  await d.db.updateProgress(s.user_id);
  return { status: "scored" };
}
