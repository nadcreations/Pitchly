import { assertEquals } from "std/assert";
import { handleVoiceWebhook } from "../functions/voice-webhook/index.ts";

function fakeStore() {
  const sessions: Record<string, any> = {
    s1: { id: "s1", user_id: "u1", vendor_call_id: "vc1", status: "in_progress" },
  };
  const transcripts: Record<string, any> = {};
  let scored: string[] = [];
  return {
    sessions, transcripts, scored,
    db: {
      findSessionByVendorCall: (v: string) =>
        Promise.resolve(Object.values(sessions).find((s) => s.vendor_call_id === v) ?? null),
      upsertTranscript: (id: string, turns: any[]) => { transcripts[id] = turns; return Promise.resolve(); },
      setSessionStatus: (id: string, st: string) => { sessions[id].status = st; return Promise.resolve(); },
      finalizeSession: (id: string, _e: string, _d: number) => Promise.resolve(),
    },
    triggerScore: (id: string) => { scored.push(id); return Promise.resolve(); },
  };
}
const turns = (n: number) => Array.from({ length: n }, (_, i) => ({
  role: i % 2 ? "prospect" : "user", text: "x", ts_ms_start: i * 1000, ts_ms_end: i * 1000 + 500 }));

Deno.test("valid call -> transcript stored, status scoring, scoring triggered", async () => {
  const f = fakeStore();
  const res = await handleVoiceWebhook(
    new Request("http://x", { method: "POST",
      body: JSON.stringify({ event: "end-of-call", call: { id: "vc1" }, transcript: turns(6), endedAt: new Date().toISOString(), durationSeconds: 300 }) }),
    f.db, f.triggerScore, () => true);
  assertEquals(res.status, 200);
  assertEquals(f.sessions.s1.status, "scoring");
  assertEquals(f.scored, ["s1"]);
});

Deno.test("duplicate delivery is idempotent (no double scoring)", async () => {
  const f = fakeStore();
  const make = () => new Request("http://x", { method: "POST",
    body: JSON.stringify({ event: "end-of-call", call: { id: "vc1" }, transcript: turns(6), durationSeconds: 300 }) });
  await handleVoiceWebhook(make(), f.db, f.triggerScore, () => true);
  await handleVoiceWebhook(make(), f.db, f.triggerScore, () => true);
  assertEquals(f.scored, ["s1"]); // triggered once only
});

Deno.test("too-short call -> abandoned, not scored", async () => {
  const f = fakeStore();
  await handleVoiceWebhook(
    new Request("http://x", { method: "POST",
      body: JSON.stringify({ event: "end-of-call", call: { id: "vc1" }, transcript: turns(1), durationSeconds: 5 }) }),
    f.db, f.triggerScore, () => true);
  assertEquals(f.sessions.s1.status, "abandoned");
  assertEquals(f.scored, []);
});

Deno.test("bad signature -> 401", async () => {
  const f = fakeStore();
  const res = await handleVoiceWebhook(
    new Request("http://x", { method: "POST", body: "{}" }),
    f.db, f.triggerScore, () => false);
  assertEquals(res.status, 401);
});
