import { createClient } from "npm:@supabase/supabase-js@2";
import { VapiVoiceVendor, type VoiceVendorClient } from "../_shared/vendor.ts";

const JSON_HEADERS = { "content-type": "application/json" };

export interface StartDeps {
  authUser(req: Request): Promise<{ id: string } | null>;
  getPersona(id: string): Promise<{ id: string; scenario_id: string; voice_id: string; system_prompt: string } | null>;
  createSession(userId: string, scenarioId: string, personaId: string): Promise<{ id: string }>;
  attachVendorCall(sessionId: string, vendorCallId: string): Promise<void>;
  setSessionFailed(sessionId: string): Promise<void>;
  vendor: VoiceVendorClient;
  webhookUrl: string;
}

export async function handleStartSession(req: Request, d: StartDeps): Promise<Response> {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "method not allowed" }), { status: 405, headers: JSON_HEADERS });
  }
  try {
    const user = await d.authUser(req);
    if (!user) {
      return new Response(JSON.stringify({ error: "unauthorized" }), { status: 401, headers: JSON_HEADERS });
    }
    let parsed: unknown;
    try {
      parsed = await req.json();
    } catch {
      parsed = null;
    }
    const personaId =
      parsed && typeof parsed === "object" && !Array.isArray(parsed)
        ? (parsed as { personaId?: unknown }).personaId
        : undefined;
    if (typeof personaId !== "string" || personaId.length === 0) {
      return new Response(JSON.stringify({ error: "personaId required" }), { status: 400, headers: JSON_HEADERS });
    }
    const persona = await d.getPersona(personaId);
    if (!persona) {
      return new Response(JSON.stringify({ error: "persona not found" }), { status: 404, headers: JSON_HEADERS });
    }
    const session = await d.createSession(user.id, persona.scenario_id, persona.id);
    try {
      const call = await d.vendor.createCall({
        systemPrompt: persona.system_prompt,
        voiceId: persona.voice_id,
        webhookUrl: d.webhookUrl,
        sessionId: session.id,
      });
      await d.attachVendorCall(session.id, call.vendorCallId);
      return new Response(
        JSON.stringify({ sessionId: session.id, clientToken: call.clientToken }),
        { status: 200, headers: JSON_HEADERS },
      );
    } catch (err) {
      // The session row exists but the call could not be started/attached.
      // Best-effort mark it terminal so it is not a silent "in_progress"
      // orphan that voice-webhook (correlates by vendor_call_id) can never
      // finalize. Swallow cleanup errors so the original cause surfaces.
      await d.setSessionFailed(session.id).catch(() => {});
      throw err;
    }
  } catch (err) {
    console.error("start-session failed:", err);
    return new Response(JSON.stringify({ error: "internal error" }), { status: 500, headers: JSON_HEADERS });
  }
}

if (import.meta.main) {
  Deno.serve((req) => {
    const sb = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false } },
    );
    const deps: StartDeps = {
      authUser: async (r) => {
        const jwt = r.headers.get("authorization")?.replace("Bearer ", "") ?? "";
        // Any non-user outcome (invalid/expired token OR a transient auth
        // fault) is treated as unauthenticated -> 401. Throwing on transient
        // errors would misclassify the common invalid-token case as 500,
        // a worse failure mode; 401 lets the client re-auth/retry.
        const { data } = await sb.auth.getUser(jwt);
        return data.user ? { id: data.user.id } : null;
      },
      getPersona: async (id) => {
        const { data, error } = await sb.from("personas")
          .select("id,scenario_id,voice_id,system_prompt").eq("id", id).maybeSingle();
        if (error) throw error;
        return data;
      },
      createSession: async (userId, scenarioId, personaId) => {
        const { data, error } = await sb.from("sessions")
          .insert({
            user_id: userId,
            scenario_id: scenarioId,
            persona_id: personaId,
            status: "in_progress",
            started_at: new Date().toISOString(),
          })
          .select("id").single();
        if (error) throw error;
        return data;
      },
      attachVendorCall: async (id, vc) => {
        const { error } = await sb.from("sessions").update({ vendor_call_id: vc }).eq("id", id);
        if (error) throw error;
      },
      setSessionFailed: async (id) => {
        const { error } = await sb.from("sessions").update({ status: "failed" }).eq("id", id);
        if (error) throw error;
      },
      vendor: new VapiVoiceVendor(
        Deno.env.get("VAPI_API_KEY")!,
        Deno.env.get("VENDOR_WEBHOOK_SECRET")!,
      ),
      webhookUrl: `${Deno.env.get("PUBLIC_FUNCTIONS_BASE_URL")!}/voice-webhook`,
    };
    return handleStartSession(req, deps);
  });
}
