import { DEFAULT_CATEGORIES } from "@trace/shared/categories";
import { describe, expect, it } from "vitest";
import { CATEGORY_COLUMNS, MAX_BOUND_VALUES, SEED_ROWS_PER_INSERT, chunk } from "./user-setup";

describe("category seeding", () => {
  it("keeps every insert under D1's bound-value limit", () => {
    // Production failed with 16 rows x 12 values = 192 in one statement.
    expect(SEED_ROWS_PER_INSERT * CATEGORY_COLUMNS).toBeLessThanOrEqual(MAX_BOUND_VALUES);
    for (const part of chunk(DEFAULT_CATEGORIES, SEED_ROWS_PER_INSERT)) {
      expect(part.length * CATEGORY_COLUMNS).toBeLessThanOrEqual(MAX_BOUND_VALUES);
    }
  });

  it("splits without losing or repeating a row", () => {
    const parts = chunk(DEFAULT_CATEGORIES, SEED_ROWS_PER_INSERT);
    expect(parts.flat()).toEqual(DEFAULT_CATEGORIES);
    expect(chunk([], 8)).toEqual([]);
  });
});
