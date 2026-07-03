import { assertEquals } from "std/assert";
import { handleScoreSession } from "../functions/score-session/index.ts";
import type { DbPort } from "../functions/_shared/ports.ts";

const good = await Deno.readTextFile("tests/fixtures/claude_good.json");
const SECRET = "test-secret";

const okDb: DbPort = {
  getSession: () => Promise.resolve({
    id: "s1", user_id: "u1", status: "scoring",
    turns: [
      { role: "user", text: "a", ts_ms_start: 0, ts_ms_end: 1 },
      { role: "prospect", text: "b", ts_ms_start: 2, ts_ms_end: 3 },
      { role: "user", text: "c", ts_ms_start: 4, ts_ms_end: 5 },
    ],
  }),
  saveScorecard: () => Promise.resolve(),
  setSessionStatus: () => Promise.resolve(),
  updateProgress: () => Promise.resolve(),
};
const okClaude = { modelVersion: "m", complete: () => Promise.resolve(good) };

function post(body: string, secret: string | null = SECRET) {
  const headers: Record<string, string> = {};
  if (secret !== null) headers["x-vendor-secret"] = secret;
  return new Request("http://x", { method: "POST", headers, body });
}

Deno.test("returns 200 + status for valid authenticated session", async () => {
  const res = await handleScoreSession(post(JSON.stringify({ sessionId: "s1" })),
    { db: okDb, claude: okClaude, vendorSecret: SECRET });
  assertEquals(res.status, 200);
  assertEquals((await res.json()).status, "scored");
});

Deno.test("401 when secret missing or wrong", async () => {
  const noHdr = await handleScoreSession(post(JSON.stringify({ sessionId: "s1" }), null),
    { db: okDb, claude: okClaude, vendorSecret: SECRET });
  assertEquals(noHdr.status, 401);
  const wrong = await handleScoreSession(post(JSON.stringify({ sessionId: "s1" }), "nope"),
    { db: okDb, claude: okClaude, vendorSecret: SECRET });
  assertEquals(wrong.status, 401);
});

Deno.test("405 for non-POST", async () => {
  const res = await handleScoreSession(
    new Request("http://x", { method: "GET", headers: { "x-vendor-secret": SECRET } }),
    { db: okDb, claude: okClaude, vendorSecret: SECRET });
  assertEquals(res.status, 405);
});

Deno.test("400 when sessionId missing", async () => {
  const res = await handleScoreSession(post("{}"),
    { db: {} as DbPort, claude: okClaude, vendorSecret: SECRET });
  assertEquals(res.status, 400);
});

Deno.test("400 when body is malformed JSON", async () => {
  const res = await handleScoreSession(post("not json"),
    { db: {} as DbPort, claude: okClaude, vendorSecret: SECRET });
  assertEquals(res.status, 400);
});

Deno.test("500 when scoreSessionCore throws unexpectedly", async () => {
  const throwingDb = {
    getSession: () => { throw new Error("boom"); },
    saveScorecard: () => Promise.resolve(),
    setSessionStatus: () => Promise.resolve(),
    updateProgress: () => Promise.resolve(),
  } as unknown as DbPort;
  const res = await handleScoreSession(post(JSON.stringify({ sessionId: "s1" })),
    { db: throwingDb, claude: okClaude, vendorSecret: SECRET });
  assertEquals(res.status, 500);
});
