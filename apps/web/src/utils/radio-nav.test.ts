import { describe, expect, it } from "vitest";
import { nextRadio, tabStop } from "./radio-nav";

const r = (checked: boolean, disabled = false) => ({ checked, disabled });

describe("tabStop", () => {
  it("is the selected choice", () => expect(tabStop([r(false), r(true), r(false)])).toBe(1));
  it("is the first usable choice when none is selected", () => expect(tabStop([r(false, true), r(false), r(false)])).toBe(1));
  it("skips a selected choice that is disabled", () => expect(tabStop([r(true, true), r(false)])).toBe(1));
  it("is -1 when nothing can be used", () => expect(tabStop([r(false, true)])).toBe(-1));
});

describe("nextRadio", () => {
  const four = [r(false), r(true), r(false, true), r(false)];
  it("moves forward and back, skipping disabled", () => {
    expect(nextRadio(four, 1, "ArrowRight")).toBe(3);
    expect(nextRadio(four, 1, "ArrowDown")).toBe(3);
    expect(nextRadio(four, 3, "ArrowLeft")).toBe(1);
    expect(nextRadio(four, 1, "ArrowUp")).toBe(0);
  });
  it("wraps at both ends", () => {
    expect(nextRadio(four, 3, "ArrowRight")).toBe(0);
    expect(nextRadio(four, 0, "ArrowLeft")).toBe(3);
  });
  it("jumps to the first and last usable choice", () => {
    expect(nextRadio([r(false, true), r(false), r(false)], 2, "Home")).toBe(1);
    expect(nextRadio(four, 0, "End")).toBe(3);
  });
  it("ignores other keys and groups with nothing usable", () => {
    expect(nextRadio(four, 1, "a")).toBeNull();
    expect(nextRadio([r(false, true)], 0, "ArrowRight")).toBeNull();
  });
});
