import { assert, assertEquals } from "std/assert";
import { handleVoiceWebhook } from "../functions/voice-webhook/index.ts";

function fakeStore() {
  const sessions: Record<string, any> = {
    s1: { id: "s1", user_id: "u1", vendor_call_id: "vc1", status: "in_progress" },
  };
  const transcripts: Record<string, any> = {};
  const scored: string[] = [];
  return {
    sessions, transcripts, scored,
    db: {
      findSessionByVendorCall: (v: string) =>
        Promise.resolve(Object.values(sessions).find((s) => s.vendor_call_id === v) ?? null),
      upsertTranscript: (id: string, t: unknown[]) => { transcripts[id] = t; return Promise.resolve(); },
      setSessionStatus: (id: string, st: string) => { sessions[id].status = st; return Promise.resolve(); },
      finalizeSession: (_id: string, _e: string, _d: number) => Promise.resolve(),
    },
    triggerScore: (id: string) => { scored.push(id); return Promise.resolve(); },
  };
}
const turns = (n: number) => Array.from({ length: n }, (_, i) => ({
  role: i % 2 ? "prospect" : "user", text: "x", ts_ms_start: i * 1000, ts_ms_end: i * 1000 + 500 }));
const post = (body: unknown) =>
  new Request("http://x", { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body) });

Deno.test("valid call -> transcript stored, status scoring, scoring triggered", async () => {
  const f = fakeStore();
  const res = await handleVoiceWebhook(
    post({ event: "end-of-call", call: { id: "vc1" }, transcript: turns(6), endedAt: new Date().toISOString(), durationSeconds: 300 }),
    f.db, f.triggerScore, () => true);
  assertEquals(res.status, 200);
  assertEquals(f.sessions.s1.status, "scoring");
  assertEquals(f.scored, ["s1"]);
});

Deno.test("duplicate delivery is idempotent (no double scoring)", async () => {
  const f = fakeStore();
  const make = () => post({ event: "end-of-call", call: { id: "vc1" }, transcript: turns(6), durationSeconds: 300 });
  await handleVoiceWebhook(make(), f.db, f.triggerScore, () => true);
  await handleVoiceWebhook(make(), f.db, f.triggerScore, () => true);
  assertEquals(f.scored, ["s1"]);
});

Deno.test("too-short call -> abandoned, not scored", async () => {
  const f = fakeStore();
  await handleVoiceWebhook(
    post({ event: "end-of-call", call: { id: "vc1" }, transcript: turns(1), durationSeconds: 5 }),
    f.db, f.triggerScore, () => true);
  assertEquals(f.sessions.s1.status, "abandoned");
  assertEquals(f.scored, []);
});

Deno.test("bad signature -> 401", async () => {
  const f = fakeStore();
  const res = await handleVoiceWebhook(post("{}"), f.db, f.triggerScore, () => false);
  assertEquals(res.status, 401);
});

Deno.test("non-POST -> 405", async () => {
  const f = fakeStore();
  const res = await handleVoiceWebhook(
    new Request("http://x", { method: "GET" }), f.db, f.triggerScore, () => true);
  assertEquals(res.status, 405);
});

Deno.test("malformed JSON (valid signature) -> 400", async () => {
  const f = fakeStore();
  const res = await handleVoiceWebhook(post("not json"), f.db, f.triggerScore, () => true);
  assertEquals(res.status, 400);
});

Deno.test("non end-of-call event -> 200 ignored", async () => {
  const f = fakeStore();
  const res = await handleVoiceWebhook(
    post({ event: "speech-update", call: { id: "vc1" } }), f.db, f.triggerScore, () => true);
  assertEquals(res.status, 200);
  assertEquals(await res.text(), "ignored");
  assertEquals(f.scored, []);
});

Deno.test("no matching session -> 404", async () => {
  const f = fakeStore();
  const res = await handleVoiceWebhook(
    post({ event: "end-of-call", call: { id: "does-not-exist" }, transcript: turns(6) }),
    f.db, f.triggerScore, () => true);
  assertEquals(res.status, 404);
});

Deno.test("triggerScore failing -> 500, session not left scoring", async () => {
  const f = fakeStore();
  const failing = (_id: string) => Promise.reject(new Error("score-session down"));
  const res = await handleVoiceWebhook(
    post({ event: "end-of-call", call: { id: "vc1" }, transcript: turns(6), durationSeconds: 300 }),
    f.db, failing, () => true);
  assertEquals(res.status, 500);
  assertEquals(f.sessions.s1.status, "in_progress");
});

// --- Vapi real-envelope tests ----------------------------------------------
// These exercise the production code path where Vapi's webhook posts a
// `{ message: { type: "end-of-call-report", ... } }` envelope with the
// `x-vapi-secret` header. The handler normalizes via vendor_webhook.ts.

const vapiFixture = JSON.parse(
  await Deno.readTextFile("tests/fixtures/vapi_end_of_call_report.json"),
);

function vapiStore(vendorCallId: string) {
  const sessions: Record<string, any> = {
    s_vapi: { id: "s_vapi", user_id: "u1", vendor_call_id: vendorCallId, status: "in_progress" },
  };
  const transcripts: Record<string, any[]> = {};
  const scored: string[] = [];
  return {
    sessions, transcripts, scored,
    db: {
      findSessionByVendorCall: (v: string) =>
        Promise.resolve(Object.values(sessions).find((s) => s.vendor_call_id === v) ?? null),
      upsertTranscript: (id: string, t: unknown[]) => { transcripts[id] = t as any[]; return Promise.resolve(); },
      setSessionStatus: (id: string, st: string) => { sessions[id].status = st; return Promise.resolve(); },
      finalizeSession: (_id: string, _e: string, _d: number) => Promise.resolve(),
    },
    triggerScore: (id: string) => { scored.push(id); return Promise.resolve(); },
  };
}

// Verifier asserting the request actually carries the x-vapi-secret header
// (matching what Vapi sends when server.secret is configured on the call).
const verifyVapiHeader = (secret: string) =>
  (req: Request, _raw: string) => req.headers.get("x-vapi-secret") === secret;

Deno.test("real Vapi envelope -> normalized, transcript stored with content-shaped turns, score triggered", async () => {
  const f = vapiStore(vapiFixture.message.call.id);
  const req = new Request("http://x", {
    method: "POST",
    headers: { "x-vapi-secret": "the-secret", "content-type": "application/json" },
    body: JSON.stringify(vapiFixture),
  });
  const res = await handleVoiceWebhook(req, f.db, f.triggerScore, verifyVapiHeader("the-secret"));
  assertEquals(res.status, 200);
  assertEquals(f.sessions.s_vapi.status, "scoring");
  assertEquals(f.scored, ["s_vapi"]);

  // The transcript stored on `transcripts.turns` must already match the shape
  // the scorer reads (role + text + ts_ms_start). No remapping happens later.
  const stored = f.transcripts.s_vapi;
  assert(Array.isArray(stored) && stored.length > 0, "transcript turns must be stored");
  // "system" entries from Vapi.messages are dropped.
  for (const t of stored) {
    assert(t.role === "user" || t.role === "prospect", `unexpected role: ${t.role}`);
    assertEquals(typeof t.text, "string");
    assertEquals(typeof t.ts_ms_start, "number");
    assertEquals(typeof t.ts_ms_end, "number");
  }
  // First non-system Vapi turn was a "bot" greeting -> mapped to "prospect"
  // with the original `message` text moved to `text`.
  assertEquals(stored[0].role, "prospect");
  assertEquals(stored[0].text, "Hey, thanks for setting this up. I'm Jordan.");
  // Seller "user" turn preserved.
  assertEquals(stored[1].role, "user");
  assert(stored[1].text.startsWith("Yeah, hi Jordan"));

  // userTurns >= MIN_USER_TURNS -> NOT abandoned.
  assert(f.sessions.s_vapi.status !== "abandoned");
});

Deno.test("real Vapi envelope -> rejected when x-vapi-secret header is missing/wrong", async () => {
  const f = vapiStore(vapiFixture.message.call.id);
  const req = new Request("http://x", {
    method: "POST",
    headers: { "x-vapi-secret": "wrong-secret" },
    body: JSON.stringify(vapiFixture),
  });
  const res = await handleVoiceWebhook(req, f.db, f.triggerScore, verifyVapiHeader("the-secret"));
  assertEquals(res.status, 401);
  assertEquals(f.scored, []);
});

Deno.test("real Vapi envelope with userTurns < MIN_USER_TURNS -> abandoned", async () => {
  // Reuse the real envelope shape but strip seller turns down to 1.
  const env = JSON.parse(JSON.stringify(vapiFixture));
  env.message.messages = env.message.messages.filter((m: any) => m.role !== "user");
  env.message.messages.push({
    role: "user",
    message: "Hi.",
    time: 1747922407000,
    endTime: 1747922407500,
    secondsFromStart: 7.0,
    duration: 500,
  });
  const f = vapiStore(env.message.call.id);
  const req = new Request("http://x", {
    method: "POST",
    headers: { "x-vapi-secret": "the-secret" },
    body: JSON.stringify(env),
  });
  const res = await handleVoiceWebhook(req, f.db, f.triggerScore, verifyVapiHeader("the-secret"));
  assertEquals(res.status, 200);
  assertEquals(f.sessions.s_vapi.status, "abandoned");
  assertEquals(f.scored, []);
});

Deno.test("non end-of-call-report Vapi event -> 200 ignored", async () => {
  const f = vapiStore("anything");
  const req = new Request("http://x", {
    method: "POST",
    headers: { "x-vapi-secret": "the-secret" },
    body: JSON.stringify({ message: { type: "speech-update", call: { id: "anything" } } }),
  });
  const res = await handleVoiceWebhook(req, f.db, f.triggerScore, verifyVapiHeader("the-secret"));
  assertEquals(res.status, 200);
  assertEquals(await res.text(), "ignored");
  assertEquals(f.scored, []);
});
