import { describe, expect, it } from "vitest";
import { likePattern } from "./admin-users.service";

describe("likePattern", () => {
  it("lowercases and escapes LIKE wildcards", () => {
    expect(likePattern("Amit")).toBe("%amit%");
    expect(likePattern("a_b%c\\")).toBe("%a\\_b\\%c\\\\%");
  });
});
