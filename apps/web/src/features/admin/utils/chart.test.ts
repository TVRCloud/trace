import { describe, expect, it } from "vitest";
import { HEIGHT, SLOT, chartSummary, dayLabel, layoutDays, niceCeil, sumDays } from "./chart";

describe("niceCeil", () => {
  it.each([[0, 1], [1, 1], [1.2, 2], [3, 5], [7, 10], [23, 50], [101, 200]])("%s rounds up to %s", (value, expected) => {
    expect(niceCeil(value)).toBe(expected);
  });
});

describe("layoutDays", () => {
  const points = [
    { date: "2026-12-01", values: [2, 1] },
    { date: "2026-12-02", values: [0, 0] },
    { date: "2026-12-03", values: [4, 1] },
  ];
  it("scales to a nice ceiling and stacks from the bottom", () => {
    const { bars, ceiling } = layoutDays(points);
    expect(ceiling).toBe(5);
    expect(bars[2]!.total).toBe(5);
    expect(bars[2]!.segments[0]).toMatchObject({ y: HEIGHT - 80, height: 80 });
    expect(bars[2]!.segments[1]).toMatchObject({ y: 0, height: 20 });
    expect(bars[1]!.segments.every((s) => s.height === 0)).toBe(true);
  });
  it("gives each day its own slot", () => {
    const { bars } = layoutDays(points);
    expect(bars[1]!.x).toBeGreaterThan(bars[0]!.x + SLOT - 1);
    expect(bars[0]!.width).toBeLessThan(SLOT);
  });
  it("copes with no data", () => {
    expect(layoutDays([]).bars).toEqual([]);
    expect(layoutDays([{ date: "2026-12-01", values: [0] }]).ceiling).toBe(1);
  });
});

describe("labels and sums", () => {
  it("reads a date as a calendar day", () => {
    expect(dayLabel("2026-12-14")).toBe("14 Dec");
    expect(dayLabel("nonsense")).toBe("nonsense");
  });
  it("sums a series or all of them", () => {
    const pts = [{ date: "2026-12-01", values: [2, 1] }, { date: "2026-12-02", values: [3, 0] }];
    expect(sumDays(pts, 0)).toBe(5);
    expect(sumDays(pts)).toBe(6);
  });
  it("summarises for screen readers", () => {
    const pts = [{ date: "2026-12-01", values: [2] }, { date: "2026-12-02", values: [7] }];
    expect(chartSummary(pts, "sign-ups")).toBe("9 sign-ups from 1 Dec to 2 Dec; the most was 7 on 2 Dec.");
    expect(chartSummary([], "sign-ups")).toBe("No sign-ups in this period.");
    expect(chartSummary([{ date: "2026-12-01", values: [0] }], "sign-ups")).toBe("No sign-ups from 1 Dec to 1 Dec.");
  });
});
