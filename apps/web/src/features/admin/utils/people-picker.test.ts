import { describe, expect, it } from "vitest";
import { MAX_PEOPLE, type Person } from "./announcement";
import { enterMayPick, pickerFull, pickerReducer } from "./people-picker";

const person = (n: number): Person => ({ id: `u${n}`, name: `Person ${n}`, email: `p${n}@example.com` });

describe("pickerReducer", () => {
  it("adds a person once", () => {
    const one = pickerReducer([], { type: "add", person: person(1) });
    expect(one).toEqual([person(1)]);
    expect(pickerReducer(one, { type: "add", person: person(1) })).toBe(one);
  });
  it("removes by id and ignores an unknown id", () => {
    const list = [person(1), person(2)];
    expect(pickerReducer(list, { type: "remove", id: "u1" })).toEqual([person(2)]);
    expect(pickerReducer(list, { type: "remove", id: "zzz" })).toEqual(list);
  });
  it("toggles: adds, then removes", () => {
    const added = pickerReducer([], { type: "toggle", person: person(1) });
    expect(added).toHaveLength(1);
    expect(pickerReducer(added, { type: "toggle", person: person(1) })).toEqual([]);
  });
  it("removes the last chip, and nothing from an empty list", () => {
    expect(pickerReducer([person(1), person(2)], { type: "removeLast" })).toEqual([person(1)]);
    const empty: readonly Person[] = [];
    expect(pickerReducer(empty, { type: "removeLast" })).toBe(empty);
  });
  it("stops at the maximum", () => {
    const full = Array.from({ length: MAX_PEOPLE }, (_, i) => person(i));
    expect(pickerFull(full)).toBe(true);
    expect(pickerReducer(full, { type: "add", person: person(9999) })).toBe(full);
    expect(pickerReducer(full, { type: "toggle", person: person(9999) })).toBe(full);
    expect(pickerReducer(full, { type: "toggle", person: person(0) })).toHaveLength(MAX_PEOPLE - 1);
  });
  it("clears", () => {
    expect(pickerReducer([person(1)], { type: "clear" })).toEqual([]);
  });
});

describe("enterMayPick", () => {
  it("only when open, long enough and not waiting on a search", () => {
    expect(enterMayPick({ open: true, ready: true, searching: false })).toBe(true);
    expect(enterMayPick({ open: true, ready: true, searching: true })).toBe(false);
    expect(enterMayPick({ open: true, ready: false, searching: false })).toBe(false);
    expect(enterMayPick({ open: false, ready: true, searching: false })).toBe(false);
  });
});
