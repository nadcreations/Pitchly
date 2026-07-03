import { assertEquals } from "std/assert";
import { DIMENSIONS, RUBRIC_VERSION, weightedOverall, letterBand } from "../functions/_shared/rubric.ts";

Deno.test("rubric version", () => assertEquals(RUBRIC_VERSION, "htc.v1"));

Deno.test("weights sum to 1.0", () => {
  assertEquals(DIMENSIONS.reduce((a, d) => a + d.weight, 0), 1.0);
});

Deno.test("weighted overall rounds correctly", () => {
  const all = Object.fromEntries(DIMENSIONS.map((d) => [d.key, 80]));
  assertEquals(weightedOverall(all), 80);
  const mixed = { rapport: 60, discovery: 90, fit: 70, objection: 80, closing: 50, composure: 100 };
  assertEquals(weightedOverall(mixed), 73); // 9+22.5+10.5+16+10+5 = 73
});

Deno.test("letter band boundaries", () => {
  assertEquals(letterBand(90), "A");
  assertEquals(letterBand(89), "B");
  assertEquals(letterBand(80), "B");
  assertEquals(letterBand(79), "C");
  assertEquals(letterBand(70), "C");
  assertEquals(letterBand(69), "D");
  assertEquals(letterBand(60), "D");
  assertEquals(letterBand(59), "F");
});

Deno.test("missing dimension scores default to 0", () => {
  assertEquals(weightedOverall({}), 0);
  assertEquals(weightedOverall({ rapport: 100 }), 15);
});
