import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { DbPort, SessionRecord } from "./ports.ts";
import { DIMENSIONS } from "./rubric.ts";
import type { Scorecard, SessionStatus } from "./types.ts";

type ScorecardRow = {
  overall: number;
  letter: string;
  dimensions: Array<{ key: string; score: number }>;
};

export class SupabaseDbPort implements DbPort {
  constructor(private sb: SupabaseClient) {}

  async getSession(id: string): Promise<SessionRecord | null> {
    const { data: s, error: sErr } = await this.sb.from("sessions")
      .select("id,user_id,status").eq("id", id).maybeSingle();
    if (sErr) throw sErr;
    if (!s) return null;
    const { data: t, error: tErr } = await this.sb.from("transcripts")
      .select("turns").eq("session_id", id).maybeSingle();
    if (tErr) throw tErr;
    return { id: s.id, user_id: s.user_id, status: s.status, turns: t?.turns ?? [] };
  }

  async saveScorecard(
    id: string,
    sc: Scorecard,
    rubricVersion: string,
    modelVersion: string,
  ): Promise<void> {
    const { error } = await this.sb.from("scorecards").upsert({
      session_id: id, overall: sc.overall, letter: sc.letter,
      dimensions: sc.dimensions, strengths: sc.strengths, gaps: sc.gaps,
      better_lines: sc.better_lines, summary: sc.summary,
      rubric_version: rubricVersion, model_version: modelVersion,
    }, { onConflict: "session_id" });
    if (error) throw error;
  }

  async setSessionStatus(id: string, status: SessionStatus): Promise<void> {
    const { error } = await this.sb.from("sessions").update({ status }).eq("id", id);
    if (error) throw error;
  }

  async updateProgress(userId: string): Promise<void> {
    const { data: cards, error: cardsErr } = await this.sb.from("scorecards")
      .select("overall,letter,dimensions,session_id,sessions!inner(user_id)")
      .eq("sessions.user_id", userId);
    if (cardsErr) throw cardsErr;
    const list = (cards ?? []) as ScorecardRow[];
    const n = list.length;
    const avg = n ? list.reduce((a, c) => a + c.overall, 0) / n : 0;
    const perDim: Record<string, number> = {};
    for (const d of DIMENSIONS) {
      const vals = list.map((c) => c.dimensions.find((x) => x.key === d.key)?.score ?? 0);
      perDim[d.key] = vals.length ? Math.round(vals.reduce((a, b) => a + b, 0) / vals.length) : 0;
    }
    // Lexicographic sort: "A" < "B" < ... < "F", so sort()[0] is the best grade.
    const best = list.map((c) => c.letter).sort()[0] ?? null;
    const now = new Date().toISOString();
    const { error: upsertErr } = await this.sb.from("progress_summaries").upsert({
      user_id: userId, sessions_completed: n,
      avg_overall: Math.round(avg), per_dimension_avg: perDim,
      best_grade: best, last_session_at: now, updated_at: now,
    }, { onConflict: "user_id" });
    if (upsertErr) throw upsertErr;
  }
}
