import { describe, expect, it } from "vitest";
import { countByAction } from "./activity-counts";

describe("countByAction", () => {
  it("counts per action, most first, with readable labels", () => {
    const rows = countByAction([{ action: "users.view" }, { action: "config.change" }, { action: "config.change" }, { action: "odd.thing" }]);
    expect(rows.map((r) => [r.action, r.count])).toEqual([["config.change", 2], ["odd.thing", 1], ["users.view", 1]]);
    expect(rows[0]!.label).toBe("Changed an app control");
    expect(rows[1]!.label).toBe("odd.thing");
  });
  it("is empty for no entries", () => {
    expect(countByAction([])).toEqual([]);
  });
});
