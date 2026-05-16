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
  assertEquals(validateScorecard(bad).ok, false);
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

Deno.test("non-object inputs fail without throwing", () => {
  for (const v of [null, undefined, "x", 42, []]) {
    assertEquals(validateScorecard(v).ok, false);
  }
});

Deno.test("null element in better_lines fails, does not throw", () => {
  const c = structuredClone(good);
  c.better_lines = [null, c.better_lines[0]];
  assertEquals(validateScorecard(c).ok, false);
});

Deno.test("better_line missing a field fails", () => {
  const c = structuredClone(good);
  delete c.better_lines[0].why;
  assertEquals(validateScorecard(c).ok, false);
});

Deno.test("fewer than 2 gaps fails", () => {
  const c = structuredClone(good);
  c.gaps = ["only one"];
  assertEquals(validateScorecard(c).ok, false);
});

Deno.test("missing summary fails", () => {
  const c = structuredClone(good);
  c.summary = "";
  assertEquals(validateScorecard(c).ok, false);
});

Deno.test("too many better_lines fails", () => {
  const c = structuredClone(good);
  c.better_lines = Array.from({ length: 11 }, () => structuredClone(good.better_lines[0]));
  assertEquals(validateScorecard(c).ok, false);
});

Deno.test("negative ts_ms fails", () => {
  const c = structuredClone(good);
  c.dimensions[0].ts_ms = -1;
  assertEquals(validateScorecard(c).ok, false);
});

Deno.test("label/weight rebuilt from canonical rubric, not trusted from input", () => {
  const c = structuredClone(good);
  delete c.dimensions[0].weight;
  delete c.dimensions[0].label;
  c.dimensions[1].weight = 0.99;
  const r = validateScorecard(c);
  assert(r.ok, r.ok ? "" : r.error);
  if (r.ok) {
    assertEquals(r.value.dimensions[0].weight, 0.15);
    assertEquals(r.value.dimensions[0].label, "Rapport & Frame Control");
    assertEquals(r.value.dimensions[1].weight, 0.25);
    assertEquals(r.value.overall, 72);
  }
});
