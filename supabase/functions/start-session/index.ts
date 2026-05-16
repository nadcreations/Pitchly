import { createClient } from "@supabase/supabase-js";
import { VapiVoiceVendor, type VoiceVendorClient } from "../_shared/vendor.ts";

const JSON_HEADERS = { "content-type": "application/json" };

export interface StartDeps {
  authUser(req: Request): Promise<{ id: string } | null>;
  getPersona(id: string): Promise<{ id: string; scenario_id: string; voice_id: string; system_prompt: string } | null>;
  createSession(userId: string, scenarioId: string, personaId: string): Promise<{ id: string }>;
  attachVendorCall(sessionId: string, vendorCallId: string): Promise<void>;
  vendor: VoiceVendorClient;
  webhookUrl: string;
}

export async function handleStartSession(req: Request, d: StartDeps): Promise<Response> {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "method not allowed" }), { status: 405, headers: JSON_HEADERS });
  }
  const user = await d.authUser(req);
  if (!user) {
    return new Response(JSON.stringify({ error: "unauthorized" }), { status: 401, headers: JSON_HEADERS });
  }
  let body: { personaId?: string };
  try {
    body = await req.json();
  } catch {
    body = {};
  }
  if (!body.personaId) {
    return new Response(JSON.stringify({ error: "personaId required" }), { status: 400, headers: JSON_HEADERS });
  }
  try {
    const persona = await d.getPersona(body.personaId);
    if (!persona) {
      return new Response(JSON.stringify({ error: "persona not found" }), { status: 404, headers: JSON_HEADERS });
    }
    const session = await d.createSession(user.id, persona.scenario_id, persona.id);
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
      vendor: new VapiVoiceVendor(Deno.env.get("VAPI_API_KEY")!),
      webhookUrl: `${Deno.env.get("PUBLIC_FUNCTIONS_BASE_URL")!}/voice-webhook`,
    };
    return handleStartSession(req, deps);
  });
}
