import { assert, assertEquals } from "std/assert";
import { scoreSessionCore } from "../functions/_shared/scoring.ts";
import type { DbPort, SessionRecord } from "../functions/_shared/ports.ts";
import type { ClaudeClient } from "../functions/_shared/claude.ts";

const good = await Deno.readTextFile("tests/fixtures/claude_good.json");

function makeDb(turns: number, status: SessionRecord["status"] = "scoring"): DbPort & { saved: any } {
  const session: SessionRecord = {
    id: "s1", user_id: "u1", status,
    turns: Array.from({ length: turns }, (_, i) => ({
      role: i % 2 ? "prospect" : "user", text: "t", ts_ms_start: i * 1000, ts_ms_end: i * 1000 + 500,
    })),
  };
  const store: any = { saved: null };
  return {
    saved: store,
    getSession: () => Promise.resolve(session),
    saveScorecard: (id, sc, rv, mv) => { store.saved = { id, sc, rv, mv }; return Promise.resolve(); },
    setSessionStatus: (_id, s) => { session.status = s; return Promise.resolve(); },
    updateProgress: () => Promise.resolve(),
  };
}
const claudeReturning = (...outs: string[]): ClaudeClient => {
  let i = 0;
  return { modelVersion: "claude-opus-4-7", complete: () => Promise.resolve(outs[Math.min(i++, outs.length - 1)]) };
};

Deno.test("short transcript -> abandoned, no Claude call", async () => {
  const db = makeDb(1);
  let called = false;
  const claude: ClaudeClient = { modelVersion: "m", complete: () => { called = true; return Promise.resolve(""); } };
  const r = await scoreSessionCore({ db, claude, sessionId: "s1" });
  assertEquals(r.status, "abandoned");
  assert(!called, "Claude must not be called for short transcript");
});

Deno.test("valid Claude output -> scored + scorecard saved", async () => {
  const db = makeDb(8);
  const r = await scoreSessionCore({ db, claude: claudeReturning(good), sessionId: "s1" });
  assertEquals(r.status, "scored");
  assertEquals(db.saved.saved.sc.overall, 72);
});

Deno.test("malformed then valid -> one reprompt -> scored", async () => {
  const db = makeDb(8);
  const r = await scoreSessionCore({ db, claude: claudeReturning("not json", good), sessionId: "s1" });
  assertEquals(r.status, "scored");
});

Deno.test("malformed twice -> failed", async () => {
  const db = makeDb(8);
  const r = await scoreSessionCore({ db, claude: claudeReturning("nope", "still nope"), sessionId: "s1" });
  assertEquals(r.status, "failed");
});

Deno.test("already scored -> idempotent no-op", async () => {
  const db = makeDb(8, "scored");
  const r = await scoreSessionCore({ db, claude: claudeReturning(good), sessionId: "s1" });
  assertEquals(r.status, "scored");
  assertEquals(db.saved.saved, null);
});
