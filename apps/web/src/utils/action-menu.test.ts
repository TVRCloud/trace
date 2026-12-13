import { describe, expect, it } from "vitest";
import { layoutMenu, menuReason, selectItem } from "./action-menu";

describe("layoutMenu", () => {
  it("sets the first destructive item apart under a separator", () => {
    const lines = layoutMenu([{ id: "edit" }, { note: "Changed 2 days ago" }, { id: "delete", destructive: true }]);
    expect(lines.map((l) => l.kind)).toEqual(["item", "note", "separator", "item"]);
  });
  it("needs no separator when the menu starts with the destructive item or has none", () => {
    expect(layoutMenu([{ destructive: true }, { id: "x" }]).map((l) => l.kind)).toEqual(["item", "item"]);
    expect(layoutMenu([{ id: "a" }, { id: "b" }]).map((l) => l.kind)).toEqual(["item", "item"]);
  });
  it("separates only once, before the first of several destructive items", () => {
    expect(layoutMenu([{ id: "a" }, { destructive: true }, { destructive: true }]).filter((l) => l.kind === "separator")).toHaveLength(1);
  });
});

describe("menuReason", () => {
  it("shows the reason only while the item is disabled", () => {
    expect(menuReason({ disabled: true, reason: "You're offline." })).toBe("You're offline.");
    expect(menuReason({ disabled: false, reason: "You're offline." })).toBeNull();
    expect(menuReason({ disabled: true, reason: null })).toBeNull();
    expect(menuReason({})).toBeNull();
  });
});

describe("selectItem", () => {
  it("runs an enabled item", () => {
    let ran = 0, prevented = 0;
    selectItem({ onSelect: () => ran++ }, { preventDefault: () => prevented++ });
    expect([ran, prevented]).toEqual([1, 0]);
  });
  it("ignores a disabled item and keeps the menu open", () => {
    let ran = 0, prevented = 0;
    selectItem({ disabled: true, onSelect: () => ran++ }, { preventDefault: () => prevented++ });
    expect([ran, prevented]).toEqual([0, 1]);
  });
});
