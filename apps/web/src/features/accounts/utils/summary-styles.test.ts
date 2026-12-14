import { describe, expect, it } from "vitest";
import { summaryColumns } from "./summary-styles";

describe("summaryColumns", () => {
  it("puts every tile in one row", () => {
    expect(summaryColumns(3)).toBe("grid-cols-3");
    expect(summaryColumns(2)).toBe("grid-cols-2");
    expect(summaryColumns(1)).toBe("grid-cols-1");
  });
});
