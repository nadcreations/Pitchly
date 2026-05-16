import { assertEquals } from "std/assert";
import { handleScoreSession } from "../functions/score-session/index.ts";
import type { DbPort } from "../functions/_shared/ports.ts";

const good = await Deno.readTextFile("tests/fixtures/claude_good.json");

Deno.test("returns 200 + status for valid session", async () => {
  const db: DbPort = {
    getSession: () => Promise.resolve({ id: "s1", user_id: "u1", status: "scoring",
      turns: [
        { role: "user", text: "a", ts_ms_start: 0, ts_ms_end: 1 },
        { role: "prospect", text: "b", ts_ms_start: 2, ts_ms_end: 3 },
        { role: "user", text: "c", ts_ms_start: 4, ts_ms_end: 5 },
      ] }),
    saveScorecard: () => Promise.resolve(),
    setSessionStatus: () => Promise.resolve(),
    updateProgress: () => Promise.resolve(),
  };
  const res = await handleScoreSession(
    new Request("http://x", { method: "POST", body: JSON.stringify({ sessionId: "s1" }) }),
    { db, claude: { modelVersion: "m", complete: () => Promise.resolve(good) } },
  );
  assertEquals(res.status, 200);
  assertEquals((await res.json()).status, "scored");
});

Deno.test("400 when sessionId missing", async () => {
  const res = await handleScoreSession(
    new Request("http://x", { method: "POST", body: "{}" }),
    { db: {} as DbPort, claude: { modelVersion: "m", complete: () => Promise.resolve("") } },
  );
  assertEquals(res.status, 400);
});
