import { describe, expect, it } from "vitest";
import { carouselHeightRem, carouselSlots, positionText, stepActive } from "./carousel";

describe("carouselSlots", () => {
  it("puts the active card in front and the next ones behind it, in order", () => {
    const slots = carouselSlots(3, 0);
    expect(slots.map((s) => s.slot)).toEqual([0, 1, 2]);
    expect(slots[0]?.front).toBe(true);
    expect(slots[1]?.topRem).toBeGreaterThan(slots[2]?.topRem ?? 99);
    expect(slots[0]?.topRem).toBeGreaterThan(slots[1]?.topRem ?? 99);
  });

  it("wraps: with card 2 in front, card 0 is next", () => {
    expect(carouselSlots(3, 2).map((s) => s.slot)).toEqual([1, 2, 0]);
  });

  it("hides cards past the stack but keeps them under the last drawn one", () => {
    const slots = carouselSlots(5, 0);
    expect(slots.map((s) => s.hidden)).toEqual([false, false, false, true, true]);
    expect(slots[3]?.topRem).toBe(slots[2]?.topRem);
    expect(slots[4]?.zIndex).toBe(slots[2]?.zIndex);
  });

  it("a single card sits at the top with nothing behind it", () => {
    expect(carouselSlots(1, 0)).toEqual([expect.objectContaining({ front: true, topRem: 0 })]);
    expect(carouselHeightRem(1)).toBe(12.5);
  });

  it("two cards leave room for one behind", () => {
    expect(carouselSlots(2, 0)[0]?.topRem).toBeCloseTo(3.875);
    expect(carouselHeightRem(2)).toBeCloseTo(16.375);
    expect(carouselHeightRem(9)).toBeCloseTo(16.375);
  });

  it("matches the mockup: front 3.875rem down, backs at 1.875rem and 0, 5rem tall", () => {
    const slots = carouselSlots(3, 0);
    expect(slots.map((s) => s.topRem)).toEqual([3.875, 1.875, 0]);
    expect(slots.map((s) => s.heightRem)).toEqual([12.5, 5, 5]);
    expect(slots.map((s) => s.insetRem)).toEqual([0, 0.9375, 1.875]);
  });
});

describe("stepActive and positionText", () => {
  it("wraps both ways", () => {
    expect(stepActive(2, 1, 3)).toBe(0);
    expect(stepActive(0, -1, 3)).toBe(2);
    expect(stepActive(0, 1, 0)).toBe(0);
  });
  it("counts from one", () => {
    expect(positionText(0, 3)).toBe("1 of 3");
  });
});
