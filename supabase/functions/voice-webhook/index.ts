import { createClient } from "@supabase/supabase-js";
import { MIN_USER_TURNS } from "../_shared/constants.ts";

export interface WebhookDb {
  findSessionByVendorCall(v: string): Promise<{ id: string; status: string } | null>;
  upsertTranscript(sessionId: string, turns: unknown[]): Promise<void>;
  setSessionStatus(sessionId: string, status: string): Promise<void>;
  finalizeSession(sessionId: string, endedAt: string, durationSeconds: number): Promise<void>;
}

export async function handleVoiceWebhook(
  req: Request,
  db: WebhookDb,
  triggerScore: (sessionId: string) => Promise<void>,
  verifySig: (req: Request, raw: string) => boolean,
): Promise<Response> {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });
  const raw = await req.text();
  if (!verifySig(req, raw)) return new Response("unauthorized", { status: 401 });
  let p: {
    event?: string;
    call?: { id?: string };
    transcript?: unknown;
    endedAt?: string;
    durationSeconds?: number;
  };
  try {
    p = JSON.parse(raw);
  } catch {
    return new Response("bad request: invalid JSON", { status: 400 });
  }
  if (p.event !== "end-of-call") return new Response("ignored", { status: 200 });

  try {
    const session = await db.findSessionByVendorCall(p.call?.id ?? "");
    if (!session) return new Response("no session", { status: 404 });
    if (["scoring", "scored", "abandoned", "failed"].includes(session.status)) {
      return new Response("already finalized", { status: 200 }); // idempotent re-delivery
    }
    const turns = Array.isArray(p.transcript) ? p.transcript : [];
    await db.upsertTranscript(session.id, turns);
    await db.finalizeSession(session.id, p.endedAt ?? new Date().toISOString(), p.durationSeconds ?? 0);

    const userTurns = turns.filter((t) => (t as { role?: string }).role === "user").length;
    if (userTurns < MIN_USER_TURNS) {
      await db.setSessionStatus(session.id, "abandoned");
      return new Response("abandoned", { status: 200 });
    }
    // Trigger scoring BEFORE marking "scoring": if triggerScore throws we return
    // 500 with the session still non-terminal, so the vendor's retry re-runs
    // this path (upserts are idempotent) instead of being short-circuited by
    // the "scoring" idempotency guard and stranding the session.
    await triggerScore(session.id);
    await db.setSessionStatus(session.id, "scoring");
    return new Response("ok", { status: 200 });
  } catch (err) {
    console.error("voice-webhook processing failed:", err);
    return new Response("internal error", { status: 500 });
  }
}

function makeVerifier(secret: string) {
  return (req: Request, _raw: string) => req.headers.get("x-vendor-secret") === secret;
}

if (import.meta.main) {
  Deno.serve((req) => {
    const sb = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false } },
    );
    const db: WebhookDb = {
      findSessionByVendorCall: async (v) => {
        const { data, error } = await sb.from("sessions")
          .select("id,status").eq("vendor_call_id", v).maybeSingle();
        if (error) throw error;
        return data;
      },
      upsertTranscript: async (id, turns) => {
        const { error } = await sb.from("transcripts")
          .upsert({ session_id: id, turns }, { onConflict: "session_id" });
        if (error) throw error;
      },
      setSessionStatus: async (id, status) => {
        const { error } = await sb.from("sessions").update({ status }).eq("id", id);
        if (error) throw error;
      },
      finalizeSession: async (id, endedAt, dur) => {
        const { error } = await sb.from("sessions")
          .update({ ended_at: endedAt, duration_seconds: dur }).eq("id", id);
        if (error) throw error;
      },
    };
    const base = Deno.env.get("PUBLIC_FUNCTIONS_BASE_URL")!;
    const triggerScore = async (sessionId: string) => {
      const res = await fetch(`${base}/score-session`, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          "x-vendor-secret": Deno.env.get("VENDOR_WEBHOOK_SECRET")!,
        },
        body: JSON.stringify({ sessionId }),
      });
      if (!res.ok) {
        const t = await res.text().catch(() => "");
        throw new Error(`score-session trigger failed: ${res.status}${t ? `: ${t.slice(0, 200)}` : ""}`);
      }
    };
    return handleVoiceWebhook(req, db, triggerScore, makeVerifier(Deno.env.get("VENDOR_WEBHOOK_SECRET")!));
  });
}
