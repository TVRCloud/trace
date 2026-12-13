import { describe, expect, it } from "vitest";
import { ariaSort, cursorOf, nextSort, popCursor, pushCursor, rangeText, sortRows } from "./table";

type Row = { name: string; seen: number | null };
const value = (r: Row, key: "name" | "seen") => r[key];
const rows: Row[] = [
  { name: "bea", seen: 5 },
  { name: "Asha", seen: null },
  { name: "Cy", seen: 9 },
];

describe("nextSort", () => {
  it("cycles ascending, descending, none", () => {
    const asc = nextSort<"name" | "seen">(null, "name");
    expect(asc).toEqual({ key: "name", direction: "asc" });
    const desc = nextSort(asc, "name");
    expect(desc).toEqual({ key: "name", direction: "desc" });
    expect(nextSort(desc, "name")).toBeNull();
    expect(nextSort(desc, "seen")).toEqual({ key: "seen", direction: "asc" });
  });
});

describe("sortRows", () => {
  it("leaves rows alone without a sort", () => {
    expect(sortRows(rows, null, value)).toBe(rows);
  });
  it("sorts text without regard to case", () => {
    expect(sortRows(rows, { key: "name", direction: "asc" }, value).map((r) => r.name)).toEqual(["Asha", "bea", "Cy"]);
    expect(sortRows(rows, { key: "name", direction: "desc" }, value).map((r) => r.name)).toEqual(["Cy", "bea", "Asha"]);
  });
  it("puts missing values last both ways", () => {
    expect(sortRows(rows, { key: "seen", direction: "asc" }, value).map((r) => r.seen)).toEqual([5, 9, null]);
    expect(sortRows(rows, { key: "seen", direction: "desc" }, value).map((r) => r.seen)).toEqual([9, 5, null]);
  });
  it("does not change the input", () => {
    const copy = [...rows];
    sortRows(rows, { key: "name", direction: "desc" }, value);
    expect(rows).toEqual(copy);
  });
});

describe("ariaSort and paging", () => {
  it("names the sort for a header", () => {
    expect(ariaSort({ key: "name", direction: "desc" }, "name")).toBe("descending");
    expect(ariaSort({ key: "name", direction: "desc" }, "seen")).toBe("none");
    expect(ariaSort(null, "name")).toBe("none");
  });
  it("words the range", () => {
    expect(rangeText(0, 25, 25, 213)).toBe("1 to 25 of 213");
    expect(rangeText(8, 25, 13, 213)).toBe("201 to 213 of 213");
    expect(rangeText(0, 25, 0, 0)).toBe("");
  });
  it("pushes and pops cursors", () => {
    const one = pushCursor([], 100);
    expect(pushCursor(one, 50)).toEqual([100, 50]);
    expect(popCursor([100, 50])).toEqual([100]);
    expect(popCursor([])).toEqual([]);
  });
  it("builds a cursor from a page only when there is a next one", () => {
    expect(cursorOf({ nextBefore: 5, nextBeforeId: "x" })).toEqual({ before: 5, id: "x" });
    expect(cursorOf({ nextBefore: null, nextBeforeId: null })).toBeUndefined();
    expect(cursorOf(undefined)).toBeUndefined();
  });
});
