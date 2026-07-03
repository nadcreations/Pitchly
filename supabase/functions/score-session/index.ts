import { createClient } from "npm:@supabase/supabase-js@2";
import { scoreSessionCore } from "../_shared/scoring.ts";
import { AnthropicClaudeClient, type ClaudeClient } from "../_shared/claude.ts";
import { SupabaseDbPort } from "../_shared/supabase_db.ts";
import type { DbPort } from "../_shared/ports.ts";
import type { SessionStatus } from "../_shared/types.ts";

const JSON_HEADERS = { "content-type": "application/json" };

export async function handleScoreSession(
  req: Request,
  deps: { db: DbPort; claude: ClaudeClient; vendorSecret: string },
): Promise<Response> {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "method not allowed" }), { status: 405, headers: JSON_HEADERS });
  }
  if (!deps.vendorSecret || req.headers.get("x-vendor-secret") !== deps.vendorSecret) {
    return new Response(JSON.stringify({ error: "unauthorized" }), { status: 401, headers: JSON_HEADERS });
  }
  let body: { sessionId?: string };
  try {
    body = await req.json();
  } catch {
    body = {};
  }
  if (!body.sessionId) {
    return new Response(JSON.stringify({ error: "sessionId required" }), { status: 400, headers: JSON_HEADERS });
  }
  let r: { status: SessionStatus };
  try {
    r = await scoreSessionCore({ db: deps.db, claude: deps.claude, sessionId: body.sessionId });
  } catch (err) {
    console.error("scoreSessionCore threw unexpectedly:", err);
    return new Response(JSON.stringify({ error: "internal error" }), { status: 500, headers: JSON_HEADERS });
  }
  return new Response(JSON.stringify(r), { status: 200, headers: JSON_HEADERS });
}

if (import.meta.main) {
  Deno.serve((req) => {
    const sb = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false } },
    );
    const claude = new AnthropicClaudeClient(
      Deno.env.get("ANTHROPIC_API_KEY")!,
      Deno.env.get("CLAUDE_MODEL") ?? "claude-opus-4-7",
    );
    return handleScoreSession(req, {
      db: new SupabaseDbPort(sb),
      claude,
      vendorSecret: Deno.env.get("VENDOR_WEBHOOK_SECRET")!,
    });
  });
}
