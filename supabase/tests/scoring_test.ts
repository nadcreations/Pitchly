import { assert, assertEquals } from "std/assert";
import { scoreSessionCore } from "../functions/_shared/scoring.ts";
import type { DbPort, SessionRecord } from "../functions/_shared/ports.ts";
import type { ClaudeClient } from "../functions/_shared/claude.ts";

const good = await Deno.readTextFile("tests/fixtures/claude_good.json");

function makeDb(turns: number, status: SessionRecord["status"] = "scoring") {
  const session: SessionRecord = {
    id: "s1",
    user_id: "u1",
    status,
    turns: Array.from({ length: turns }, (_, i) => ({
      role: i % 2 ? "prospect" : "user",
      text: "t",
      ts_ms_start: i * 1000,
      ts_ms_end: i * 1000 + 500,
    })),
  };
  const store = {
    lastSave: null as null | { id: string; sc: { overall: number }; rv: string; mv: string },
    statuses: [] as string[],
    progressUpdated: 0,
  };
  const db: DbPort = {
    getSession: () => Promise.resolve(session),
    saveScorecard: (id, sc, rv, mv) => {
      store.lastSave = { id, sc: sc as unknown as { overall: number }, rv, mv };
      return Promise.resolve();
    },
    setSessionStatus: (_id, st) => {
      session.status = st;
      store.statuses.push(st);
      return Promise.resolve();
    },
    updateProgress: () => {
      store.progressUpdated++;
      return Promise.resolve();
    },
  };
  return { db, store, session };
}

const claudeReturning = (...outs: string[]): ClaudeClient => {
  let i = 0;
  return {
    modelVersion: "claude-opus-4-7",
    complete: () => Promise.resolve(outs[Math.min(i++, outs.length - 1)]),
  };
};

Deno.test("short transcript -> abandoned, no Claude call", async () => {
  const { db } = makeDb(1);
  let called = false;
  const claude: ClaudeClient = {
    modelVersion: "m",
    complete: () => { called = true; return Promise.resolve(""); },
  };
  const r = await scoreSessionCore({ db, claude, sessionId: "s1" });
  assertEquals(r.status, "abandoned");
  assert(!called, "Claude must not be called for short transcript");
});

Deno.test("valid Claude output -> scored + scorecard saved", async () => {
  const { db, store } = makeDb(8);
  const r = await scoreSessionCore({ db, claude: claudeReturning(good), sessionId: "s1" });
  assertEquals(r.status, "scored");
  assertEquals(store.lastSave?.sc.overall, 72);
  assertEquals(store.progressUpdated, 1);
});

Deno.test("malformed then valid -> one reprompt -> scored", async () => {
  const { db } = makeDb(8);
  const r = await scoreSessionCore({ db, claude: claudeReturning("not json", good), sessionId: "s1" });
  assertEquals(r.status, "scored");
});

Deno.test("malformed twice -> failed", async () => {
  const { db } = makeDb(8);
  const r = await scoreSessionCore({ db, claude: claudeReturning("nope", "still nope"), sessionId: "s1" });
  assertEquals(r.status, "failed");
});

Deno.test("already scored -> idempotent no-op", async () => {
  const { db, store } = makeDb(8, "scored");
  const r = await scoreSessionCore({ db, claude: claudeReturning(good), sessionId: "s1" });
  assertEquals(r.status, "scored");
  assertEquals(store.lastSave, null);
});

Deno.test("claude.complete throwing -> failed, not stuck in scoring", async () => {
  const { db, store, session } = makeDb(8);
  const claude: ClaudeClient = {
    modelVersion: "m",
    complete: () => Promise.reject(new Error("API down")),
  };
  const r = await scoreSessionCore({ db, claude, sessionId: "s1" });
  assertEquals(r.status, "failed");
  assertEquals(session.status, "failed");
  assert(store.statuses.includes("failed"));
  assertEquals(store.lastSave, null);
});

Deno.test("updateProgress throwing -> failed, session not left scored", async () => {
  const { db, store, session } = makeDb(8);
  db.updateProgress = () => Promise.reject(new Error("progress db down"));
  const r = await scoreSessionCore({ db, claude: claudeReturning(good), sessionId: "s1" });
  assertEquals(r.status, "failed");
  assertEquals(session.status, "failed");
  assert(store.lastSave !== null, "scorecard saved before failure -> re-run self-heals");
});

Deno.test("```json fenced output is parsed without a reprompt", async () => {
  const { db } = makeDb(8);
  let calls = 0;
  const claude: ClaudeClient = {
    modelVersion: "m",
    complete: () => { calls++; return Promise.resolve("```json\n" + good + "\n```"); },
  };
  const r = await scoreSessionCore({ db, claude, sessionId: "s1" });
  assertEquals(r.status, "scored");
  assertEquals(calls, 1);
});

Deno.test("bare ``` fenced output is parsed without a reprompt", async () => {
  const { db } = makeDb(8);
  let calls = 0;
  const claude: ClaudeClient = {
    modelVersion: "m",
    complete: () => { calls++; return Promise.resolve("```\n" + good + "\n```"); },
  };
  const r = await scoreSessionCore({ db, claude, sessionId: "s1" });
  assertEquals(r.status, "scored");
  assertEquals(calls, 1);
});
