import { buildScoringPrompt, type ClaudeClient } from "./claude.ts";
import { validateScorecard, type ValidationResult } from "./scorecard_schema.ts";
import { RUBRIC_VERSION } from "./rubric.ts";
import { MIN_USER_TURNS } from "./constants.ts";
import type { DbPort } from "./ports.ts";
import type { SessionStatus } from "./types.ts";

export interface ScoreDeps { db: DbPort; claude: ClaudeClient; sessionId: string; }

// Strips an optional ```json ... ``` (or bare ``` ... ```) fence. Claude is
// instructed not to use one, but that instruction is not 100% reliable.
// Returns null if the result is not parseable JSON.
function parse(raw: string): unknown {
  try {
    return JSON.parse(raw.trim().replace(/^```(?:json)?\s*|```$/g, ""));
  } catch {
    return null;
  }
}

export async function scoreSessionCore(d: ScoreDeps): Promise<{ status: SessionStatus }> {
  const s = await d.db.getSession(d.sessionId);
  if (!s) return { status: "failed" };
  if (s.status === "scored") return { status: "scored" };          // idempotent re-delivery
  if (s.status === "abandoned" || s.status === "failed") return { status: s.status };
  // NOTE: concurrent double-delivery of the same in-flight session is mitigated
  // at the webhook layer (idempotent by vendor_call_id). A DB-level CAS is a
  // documented future hardening, intentionally out of scope for this task.

  const userTurns = s.turns.filter((t) => t.role === "user").length;
  if (userTurns < MIN_USER_TURNS) {
    await d.db.setSessionStatus(s.id, "abandoned");
    return { status: "abandoned" };
  }

  try {
    const { system, user } = buildScoringPrompt(s.turns);
    let out = await d.claude.complete(system, user);
    let p = parse(out);
    let v: ValidationResult = p === null
      ? { ok: false as const, error: "bad json" }
      : validateScorecard(p);
    if (!v.ok) {
      out = await d.claude.complete(
        system + "\nYour previous reply was invalid. Reply with ONLY the JSON object.",
        user,
      );
      p = parse(out);
      v = p === null ? { ok: false as const, error: "bad json" } : validateScorecard(p);
    }
    if (!v.ok) {
      await d.db.setSessionStatus(s.id, "failed");
      return { status: "failed" };
    }
    await d.db.saveScorecard(s.id, v.value, RUBRIC_VERSION, d.claude.modelVersion);
    // updateProgress BEFORE the terminal "scored" status: if it throws, the
    // session stays non-terminal so a re-run self-heals (saveScorecard is an
    // idempotent upsert; updateProgress recomputes from all scorecards).
    await d.db.updateProgress(s.user_id);
    await d.db.setSessionStatus(s.id, "scored");
    return { status: "scored" };
  } catch {
    // Claude API failure / exhausted retries / DB error: mark failed so the
    // session is never stuck in "scoring" forever (user can re-score).
    await d.db.setSessionStatus(s.id, "failed");
    return { status: "failed" };
  }
}
