import { assert, assertEquals, assertStringIncludes } from "std/assert";
import { buildScoringPrompt, AnthropicClaudeClient } from "../functions/_shared/claude.ts";

Deno.test("scoring prompt includes rubric + transcript + JSON-only instruction", () => {
  const p = buildScoringPrompt([
    { role: "user", text: "Tell me about your goals", ts_ms_start: 0, ts_ms_end: 900 },
    { role: "prospect", text: "I want to scale", ts_ms_start: 1000, ts_ms_end: 1800 },
  ]);
  assertStringIncludes(p.system, "Discovery Depth");
  assertStringIncludes(p.system, "JSON");
  assertStringIncludes(p.user, "I want to scale");
});

Deno.test("client retries on 503 then succeeds", async () => {
  let calls = 0;
  const fakeFetch = ((_u: string, _i: RequestInit) => {
    calls++;
    if (calls < 2) return Promise.resolve(new Response("err", { status: 503 }));
    return Promise.resolve(new Response(JSON.stringify({ content: [{ type: "text", text: "OK" }] }), { status: 200 }));
  }) as typeof fetch;
  const c = new AnthropicClaudeClient("key", "claude-opus-4-7", fakeFetch, 0);
  const out = await c.complete("sys", "usr");
  assertEquals(out, "OK");
  assert(calls === 2, `expected 2 calls, got ${calls}`);
});
