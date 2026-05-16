import { assert, assertEquals } from "std/assert";
import { handleStartSession, type StartDeps } from "../functions/start-session/index.ts";
import { FakeVoiceVendor } from "../functions/_shared/vendor.ts";

function deps(overrides: Partial<StartDeps> = {}): StartDeps {
  return {
    authUser: () => Promise.resolve({ id: "u1" }),
    getPersona: () => Promise.resolve({ id: "p1", scenario_id: "sc1", voice_id: "voice_warm_male", system_prompt: "BE JORDAN" }),
    createSession: () => Promise.resolve({ id: "sess1" }),
    attachVendorCall: () => Promise.resolve(),
    setSessionFailed: () => Promise.resolve(),
    vendor: new FakeVoiceVendor(),
    webhookUrl: "https://h/voice-webhook",
    ...overrides,
  };
}
const post = (b: unknown, auth = "Bearer t") =>
  new Request("http://x", { method: "POST", headers: { authorization: auth }, body: JSON.stringify(b) });

Deno.test("unauthenticated -> 401", async () => {
  const res = await handleStartSession(post({ personaId: "p1" }), deps({ authUser: () => Promise.resolve(null) }));
  assertEquals(res.status, 401);
});

Deno.test("missing personaId -> 400", async () => {
  const res = await handleStartSession(post({}), deps());
  assertEquals(res.status, 400);
});

Deno.test("non-object body -> 400", async () => {
  const res = await handleStartSession(post(42), deps());
  assertEquals(res.status, 400);
});

Deno.test("persona not found -> 404", async () => {
  const res = await handleStartSession(post({ personaId: "nope" }), deps({ getPersona: () => Promise.resolve(null) }));
  assertEquals(res.status, 404);
});

Deno.test("happy path -> 200 with sessionId + clientToken", async () => {
  const res = await handleStartSession(post({ personaId: "p1" }), deps());
  assertEquals(res.status, 200);
  const j = await res.json();
  assertEquals(j.sessionId, "sess1");
  assert(j.clientToken.length > 0);
});

Deno.test("non-POST -> 405", async () => {
  const res = await handleStartSession(
    new Request("http://x", { method: "GET", headers: { authorization: "Bearer t" } }), deps());
  assertEquals(res.status, 405);
});

Deno.test("createSession throwing -> 500", async () => {
  const res = await handleStartSession(post({ personaId: "p1" }),
    deps({ createSession: () => Promise.reject(new Error("db down")) }));
  assertEquals(res.status, 500);
});

Deno.test("vendor.createCall throwing -> 500 and session marked failed (no orphan)", async () => {
  let failed: string | null = null;
  const res = await handleStartSession(post({ personaId: "p1" }), deps({
    vendor: { createCall: () => Promise.reject(new Error("vapi down")) },
    setSessionFailed: (id: string) => { failed = id; return Promise.resolve(); },
  }));
  assertEquals(res.status, 500);
  assertEquals(failed, "sess1");
});
