import { assert, assertEquals } from "std/assert";
import { validateScorecard } from "../functions/_shared/scorecard_schema.ts";

const good = JSON.parse(await Deno.readTextFile("tests/fixtures/claude_good.json"));
const bad = JSON.parse(await Deno.readTextFile("tests/fixtures/claude_malformed.json"));

Deno.test("valid scorecard passes and computes overall/letter", () => {
  const r = validateScorecard(good);
  assert(r.ok, r.ok ? "" : r.error);
  if (r.ok) { assertEquals(r.value.overall, 72); assertEquals(r.value.letter, "C"); }
});

Deno.test("missing dimensions fails", () => {
  const r = validateScorecard(bad);
  assertEquals(r.ok, false);
});

Deno.test("wrong dimension key fails", () => {
  const c = structuredClone(good);
  c.dimensions[0].key = "wrong";
  assertEquals(validateScorecard(c).ok, false);
});

Deno.test("out-of-range score fails", () => {
  const c = structuredClone(good);
  c.dimensions[1].score = 130;
  assertEquals(validateScorecard(c).ok, false);
});
