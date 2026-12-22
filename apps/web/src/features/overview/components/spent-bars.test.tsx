// @vitest-environment jsdom
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { chartBars } from "../utils/bars";
import { SpentBars } from "./spent-bars";

const periods = ["2026-11", "2026-12"].map((key) => ({ key, income: 100_000, spent: { needs: 30_000, wants: 10_000, unsorted: 0 } }));

afterEach(cleanup);

describe("SpentBars", () => {
  it("stacks spent at the bottom and kept above it", () => {
    const { bars, ticks } = chartBars(periods);
    render(<SpentBars bars={bars} ticks={ticks} active="2026-12" onActive={() => {}} hidden={false} />);
    const stack = screen.getByRole("button", { name: /Dec 2026/ }).querySelector("span > span");
    expect(stack?.className).toContain("flex-col-reverse");
    const segments = stack?.querySelectorAll(":scope > span:not(.absolute)") ?? [];
    expect(segments[0]?.className).toContain("rounded-b-chip");
    expect(segments[1]?.className).toContain("bg-ink");
  });
});
