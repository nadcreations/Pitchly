import { createClient } from "@supabase/supabase-js";

const MIN_USER_TURNS = 2;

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
  const raw = await req.text();
  if (!verifySig(req, raw)) return new Response("unauthorized", { status: 401 });
  const p = JSON.parse(raw);
  if (p.event !== "end-of-call") return new Response("ignored", { status: 200 });

  const session = await db.findSessionByVendorCall(p.call?.id);
  if (!session) return new Response("no session", { status: 404 });
  if (["scoring", "scored", "abandoned", "failed"].includes(session.status))
    return new Response("already finalized", { status: 200 }); // idempotent

  const turns = Array.isArray(p.transcript) ? p.transcript : [];
  await db.upsertTranscript(session.id, turns);
  await db.finalizeSession(session.id, p.endedAt ?? new Date().toISOString(), p.durationSeconds ?? 0);

  const userTurns = turns.filter((t: any) => t.role === "user").length;
  if (userTurns < MIN_USER_TURNS) {
    await db.setSessionStatus(session.id, "abandoned");
    return new Response("abandoned", { status: 200 });
  }
  await db.setSessionStatus(session.id, "scoring");
  await triggerScore(session.id);
  return new Response("ok", { status: 200 });
}

function makeVerifier(secret: string) {
  return (req: Request, _raw: string) => req.headers.get("x-vendor-secret") === secret;
}

if (import.meta.main) {
  Deno.serve(async (req) => {
    const sb = createClient(
      Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false } });
    const db: WebhookDb = {
      findSessionByVendorCall: async (v) => {
        const { data } = await sb.from("sessions").select("id,status").eq("vendor_call_id", v).maybeSingle();
        return data;
      },
      upsertTranscript: async (id, turns) => {
        await sb.from("transcripts").upsert({ session_id: id, turns }, { onConflict: "session_id" });
      },
      setSessionStatus: async (id, status) => { await sb.from("sessions").update({ status }).eq("id", id); },
      finalizeSession: async (id, endedAt, dur) => {
        await sb.from("sessions").update({ ended_at: endedAt, duration_seconds: dur }).eq("id", id);
      },
    };
    const base = Deno.env.get("PUBLIC_FUNCTIONS_BASE_URL")!;
    const triggerScore = async (sessionId: string) => {
      await fetch(`${base}/score-session`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-vendor-secret": Deno.env.get("VENDOR_WEBHOOK_SECRET")! },
        body: JSON.stringify({ sessionId }),
      });
    };
    return handleVoiceWebhook(req, db, triggerScore, makeVerifier(Deno.env.get("VENDOR_WEBHOOK_SECRET")!));
  });
}
