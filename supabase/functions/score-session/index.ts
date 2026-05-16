import { createClient } from "@supabase/supabase-js";
import { scoreSessionCore } from "../_shared/scoring.ts";
import { AnthropicClaudeClient, type ClaudeClient } from "../_shared/claude.ts";
import { SupabaseDbPort } from "../_shared/supabase_db.ts";
import type { DbPort } from "../_shared/ports.ts";

export async function handleScoreSession(
  req: Request,
  deps: { db: DbPort; claude: ClaudeClient },
): Promise<Response> {
  let body: { sessionId?: string };
  try { body = await req.json(); } catch { body = {}; }
  if (!body.sessionId) return new Response(JSON.stringify({ error: "sessionId required" }), { status: 400 });
  const r = await scoreSessionCore({ db: deps.db, claude: deps.claude, sessionId: body.sessionId });
  return new Response(JSON.stringify(r), { status: 200, headers: { "content-type": "application/json" } });
}

if (import.meta.main) {
  Deno.serve((req) => {
    const sb = createClient(
      Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false } });
    const claude = new AnthropicClaudeClient(
      Deno.env.get("ANTHROPIC_API_KEY")!, Deno.env.get("CLAUDE_MODEL") ?? "claude-opus-4-7");
    return handleScoreSession(req, { db: new SupabaseDbPort(sb), claude });
  });
}
