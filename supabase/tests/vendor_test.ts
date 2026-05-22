import { assertEquals, assertRejects, assertStringIncludes } from "std/assert";
import { FakeVoiceVendor, VapiVoiceVendor } from "../functions/_shared/vendor.ts";

Deno.test("fake vendor returns deterministic ids", async () => {
  const v = new FakeVoiceVendor();
  const r = await v.createCall({ systemPrompt: "p", voiceId: "v", webhookUrl: "w", sessionId: "s1" });
  assertEquals(r.vendorCallId, "fake-call-s1");
  assertEquals(r.clientToken, "fake-token-s1");
});

Deno.test("vapi adapter posts system prompt + webhook + server.secret", async () => {
  let body: any = null;
  const fakeFetch = ((_u: string, init: RequestInit) => {
    body = JSON.parse(init.body as string);
    return Promise.resolve(new Response(JSON.stringify({ id: "vc1", token: "tok" }), { status: 201 }));
  }) as typeof fetch;
  const v = new VapiVoiceVendor("key", "hook-secret-xyz", fakeFetch);
  const r = await v.createCall({ systemPrompt: "BE JORDAN", voiceId: "voice_warm_male", webhookUrl: "https://h/wh", sessionId: "s9" });
  assertEquals(r.vendorCallId, "vc1");
  assertEquals(r.clientToken, "tok");
  assertStringIncludes(JSON.stringify(body), "BE JORDAN");
  assertStringIncludes(JSON.stringify(body), "https://h/wh");
  // server.secret is what lets Vapi authenticate its webhook callbacks.
  assertEquals(body.server.secret, "hook-secret-xyz");
  assertEquals(body.server.url, "https://h/wh");
});

Deno.test("vapi adapter throws on non-ok response (drains + includes body)", async () => {
  const fakeFetch = ((_u: string, _i: RequestInit) =>
    Promise.resolve(new Response('{"message":"bad api key"}', { status: 401 }))) as typeof fetch;
  const v = new VapiVoiceVendor("bad-key", "s", fakeFetch);
  await assertRejects(
    () => v.createCall({ systemPrompt: "p", voiceId: "v", webhookUrl: "w", sessionId: "s" }),
    Error,
    "401",
  );
});

Deno.test("vapi adapter throws on 2xx with invalid JSON body", async () => {
  const fakeFetch = ((_u: string, _i: RequestInit) =>
    Promise.resolve(new Response("not json", { status: 200 }))) as typeof fetch;
  const v = new VapiVoiceVendor("key", "s", fakeFetch);
  await assertRejects(
    () => v.createCall({ systemPrompt: "p", voiceId: "v", webhookUrl: "w", sessionId: "s" }),
    Error,
    "not valid JSON",
  );
});

Deno.test("vapi adapter throws when response is missing id or token", async () => {
  const fakeFetch = ((_u: string, _i: RequestInit) =>
    Promise.resolve(new Response(JSON.stringify({ id: "only-id" }), { status: 200 }))) as typeof fetch;
  const v = new VapiVoiceVendor("key", "s", fakeFetch);
  await assertRejects(
    () => v.createCall({ systemPrompt: "p", voiceId: "v", webhookUrl: "w", sessionId: "s" }),
    Error,
    "missing id or token",
  );
});
