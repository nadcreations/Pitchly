import { assert, assertEquals, assertStringIncludes } from "std/assert";
import { FakeVoiceVendor, VapiVoiceVendor } from "../functions/_shared/vendor.ts";

Deno.test("fake vendor returns deterministic ids", async () => {
  const v = new FakeVoiceVendor();
  const r = await v.createCall({ systemPrompt: "p", voiceId: "v", webhookUrl: "w", sessionId: "s1" });
  assertEquals(r.vendorCallId, "fake-call-s1");
  assert(r.clientToken.length > 0);
});

Deno.test("vapi adapter posts system prompt + webhook", async () => {
  let body: any = null;
  const fakeFetch = ((_u: string, init: RequestInit) => {
    body = JSON.parse(init.body as string);
    return Promise.resolve(new Response(JSON.stringify({ id: "vc1", token: "tok" }), { status: 201 }));
  }) as typeof fetch;
  const v = new VapiVoiceVendor("key", fakeFetch);
  const r = await v.createCall({ systemPrompt: "BE JORDAN", voiceId: "voice_warm_male", webhookUrl: "https://h/wh", sessionId: "s9" });
  assertEquals(r.vendorCallId, "vc1");
  assertEquals(r.clientToken, "tok");
  assertStringIncludes(JSON.stringify(body), "BE JORDAN");
  assertStringIncludes(JSON.stringify(body), "https://h/wh");
});
