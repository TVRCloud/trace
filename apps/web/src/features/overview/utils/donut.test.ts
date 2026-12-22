import { describe, expect, it } from "vitest";
import { donutArcs, donutLabel, donutSlices } from "./donut";

const row = (id: string, value: number) => ({ id, name: id, value });

describe("donutSlices", () => {
  it("keeps the biggest four and folds the rest into Other, percents add to 100", () => {
    const slices = donutSlices([row("a", 20000), row("b", 10850), row("c", 6420), row("d", 2700), row("e", 1000), row("f", 430)]);
    expect(slices.map((s) => s.name)).toEqual(["a", "b", "c", "d", "Other"]);
    expect(slices.reduce((s, x) => s + x.percent, 0)).toBe(100);
    expect(slices.at(-1)?.value).toBe(1430);
    expect(slices.at(-1)?.other).toBe(true);
  });

  it("does not make an Other of one lonely category", () => {
    expect(donutSlices([row("a", 5), row("b", 4), row("c", 3), row("d", 2), row("e", 1)]).map((s) => s.name)).toEqual(["a", "b", "c", "d", "e"]);
  });

  it("drops zero rows and gives nothing for nothing spent", () => {
    expect(donutSlices([row("a", 0)])).toEqual([]);
    expect(donutSlices([row("a", 0), row("b", 7)]).map((s) => s.name)).toEqual(["b"]);
  });

  it("uses the largest remainder so 1/3 each is 34, 33, 33", () => {
    expect(donutSlices([row("a", 1), row("b", 1), row("c", 1)]).map((s) => s.percent).sort()).toEqual([33, 33, 34]);
  });
});

describe("donutArcs", () => {
  it("lays arcs end to end round the ring", () => {
    const arcs = donutArcs([{ key: "a", value: 1 }, { key: "b", value: 3 }], 100, 0);
    expect(arcs[0]).toEqual({ key: "a", dash: 25, gap: 75, offset: -0 });
    expect(arcs[1]).toEqual({ key: "b", dash: 75, gap: 25, offset: -25 });
  });
  it("leaves a gap between slices but not round a single one", () => {
    expect(donutArcs([{ key: "a", value: 1 }, { key: "b", value: 1 }], 100, 4)[0]?.dash).toBe(46);
    expect(donutArcs([{ key: "a", value: 1 }], 100, 4)[0]?.dash).toBe(100);
  });
});

describe("donutLabel", () => {
  it("reads the slices out", () => {
    expect(donutLabel(donutSlices([row("Rent", 3), row("Fuel", 1)]))).toBe("Rent 75%, Fuel 25%");
  });
});
