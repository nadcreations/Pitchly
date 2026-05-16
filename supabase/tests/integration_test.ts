import { assertEquals } from "std/assert";
import { handleStartSession, type StartDeps } from "../functions/start-session/index.ts";
import { handleVoiceWebhook, type WebhookDb } from "../functions/voice-webhook/index.ts";
import { handleScoreSession } from "../functions/score-session/index.ts";
import { FakeVoiceVendor } from "../functions/_shared/vendor.ts";
import type { DbPort } from "../functions/_shared/ports.ts";

const good = await Deno.readTextFile("tests/fixtures/claude_good.json");
const SECRET = "integration-secret";

Deno.test("start -> webhook -> score (all fakes, hardened handlers)", async () => {
  const sessions: Record<string, any> = {};
  const transcripts: Record<string, any[]> = {};
  let seq = 0;

  const startDeps: StartDeps = {
    authUser: () => Promise.resolve({ id: "u1" }),
    getPersona: () => Promise.resolve({ id: "p1", scenario_id: "sc1", voice_id: "v", system_prompt: "BE" }),
    createSession: () => {
      const id = `s${++seq}`;
      sessions[id] = { id, user_id: "u1", status: "in_progress" };
      return Promise.resolve({ id });
    },
    attachVendorCall: (id, vc) => { sessions[id].vendor_call_id = vc; return Promise.resolve(); },
    setSessionFailed: (id) => { sessions[id].status = "failed"; return Promise.resolve(); },
    vendor: new FakeVoiceVendor(),
    webhookUrl: "https://h/voice-webhook",
  };
  const startRes = await handleStartSession(
    new Request("http://x", {
      method: "POST",
      headers: { authorization: "Bearer t" },
      body: JSON.stringify({ personaId: "p1" }),
    }),
    startDeps,
  );
  assertEquals(startRes.status, 200);
  const { sessionId } = await startRes.json();
  assertEquals(sessions[sessionId].vendor_call_id, `fake-call-${sessionId}`);

  const whDb: WebhookDb = {
    findSessionByVendorCall: (v) =>
      Promise.resolve(Object.values(sessions).find((s) => s.vendor_call_id === v) ?? null),
    upsertTranscript: (id, t) => { transcripts[id] = t as any[]; return Promise.resolve(); },
    setSessionStatus: (id, st) => { sessions[id].status = st; return Promise.resolve(); },
    finalizeSession: () => Promise.resolve(), // endedAt/duration not asserted here
  };
  let scoredId = "";
  const whRes = await handleVoiceWebhook(
    new Request("http://x", {
      method: "POST",
      body: JSON.stringify({
        event: "end-of-call",
        call: { id: `fake-call-${sessionId}` },
        transcript: [
          { role: "user", text: "why now", ts_ms_start: 0, ts_ms_end: 1 },
          { role: "prospect", text: "plateau", ts_ms_start: 2, ts_ms_end: 3 },
          { role: "user", text: "cost?", ts_ms_start: 4, ts_ms_end: 5 },
        ],
        durationSeconds: 200,
      }),
    }),
    whDb,
    (id) => { scoredId = id; return Promise.resolve(); },
    () => true,
  );
  assertEquals(whRes.status, 200);
  assertEquals(sessions[sessionId].status, "scoring");
  assertEquals(scoredId, sessionId);

  const scDb: DbPort = {
    getSession: () =>
      Promise.resolve({ id: sessionId, user_id: "u1", status: "scoring", turns: transcripts[sessionId] }),
    saveScorecard: () => Promise.resolve(),
    setSessionStatus: (id, st) => { sessions[id].status = st; return Promise.resolve(); },
    updateProgress: () => Promise.resolve(),
  };
  const scRes = await handleScoreSession(
    new Request("http://x", {
      method: "POST",
      headers: { "x-vendor-secret": SECRET },
      body: JSON.stringify({ sessionId }),
    }),
    { db: scDb, claude: { modelVersion: "claude-opus-4-7", complete: () => Promise.resolve(good) }, vendorSecret: SECRET },
  );
  assertEquals(scRes.status, 200);
  assertEquals((await scRes.json()).status, "scored");
  assertEquals(sessions[sessionId].status, "scored");
});
