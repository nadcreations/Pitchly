import { assertEquals, assertRejects, assertStringIncludes } from "std/assert";
import { AnthropicClaudeClient, buildScoringPrompt } from "../functions/_shared/claude.ts";

const ok = (body: unknown) =>
  Promise.resolve(new Response(JSON.stringify(body), { status: 200 }));

Deno.test("scoring prompt includes rubric + transcript + JSON-only instruction", () => {
  const p = buildScoringPrompt([
    { role: "user", text: "Tell me about your goals", ts_ms_start: 0, ts_ms_end: 900 },
    { role: "prospect", text: "I want to scale", ts_ms_start: 1000, ts_ms_end: 1800 },
  ]);
  assertStringIncludes(p.system, "Discovery Depth");
  assertStringIncludes(p.system, "JSON");
  assertStringIncludes(p.user, "I want to scale");
});

Deno.test("scoring prompt wraps the transcript as untrusted data", () => {
  const p = buildScoringPrompt([{ role: "user", text: "hi", ts_ms_start: 0, ts_ms_end: 1 }]);
  assertStringIncludes(p.user, "<transcript>");
  assertStringIncludes(p.user, "</transcript>");
  assertStringIncludes(p.user, "untrusted");
});

Deno.test("client retries on 503 then succeeds", async () => {
  let calls = 0;
  const fakeFetch = ((_u: string, _i: RequestInit) => {
    calls++;
    if (calls < 2) return Promise.resolve(new Response("err", { status: 503 }));
    return ok({ content: [{ type: "text", text: "OK" }] });
  }) as typeof fetch;
  const c = new AnthropicClaudeClient("key", "claude-opus-4-7", fakeFetch, 0);
  assertEquals(await c.complete("sys", "usr"), "OK");
  assertEquals(calls, 2);
});

Deno.test("non-retryable 4xx breaks immediately and throws", async () => {
  let calls = 0;
  const fakeFetch = ((_u: string, _i: RequestInit) => {
    calls++;
    return Promise.resolve(new Response("bad key", { status: 401 }));
  }) as typeof fetch;
  const c = new AnthropicClaudeClient("key", "m", fakeFetch, 0);
  await assertRejects(() => c.complete("s", "u"), Error, "401");
  assertEquals(calls, 1);
});

Deno.test("retries exhausted throws after maxAttempts", async () => {
  let calls = 0;
  const fakeFetch = ((_u: string, _i: RequestInit) => {
    calls++;
    return Promise.resolve(new Response("down", { status: 503 }));
  }) as typeof fetch;
  const c = new AnthropicClaudeClient("key", "m", fakeFetch, 0, 3);
  await assertRejects(() => c.complete("s", "u"), Error, "Claude call failed");
  assertEquals(calls, 3);
});

Deno.test("selects the text block even when not first", async () => {
  const fakeFetch = (() =>
    ok({ content: [{ type: "tool_use" }, { type: "text", text: "PICK ME" }] })) as typeof fetch;
  const c = new AnthropicClaudeClient("key", "m", fakeFetch, 0);
  assertEquals(await c.complete("s", "u"), "PICK ME");
});

Deno.test("200 with no text block throws", async () => {
  const fakeFetch = (() => ok({ content: [{ type: "tool_use" }] })) as typeof fetch;
  const c = new AnthropicClaudeClient("key", "m", fakeFetch, 0);
  await assertRejects(() => c.complete("s", "u"), Error, "no text block");
});

Deno.test("200 with invalid JSON body throws", async () => {
  const fakeFetch = (() =>
    Promise.resolve(new Response("not json", { status: 200 }))) as typeof fetch;
  const c = new AnthropicClaudeClient("key", "m", fakeFetch, 0);
  await assertRejects(() => c.complete("s", "u"), Error, "not valid JSON");
});
