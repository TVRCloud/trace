import { describe, expect, it } from "vitest";
import golden from "./account-colour-golden.json";
import { autoAccountColor } from "./account-colour";
import type { AccountColor, AccountType } from "./accounts";

// The golden file is shared with the Android app: both must pick the same colour for the same accounts.

describe("account-colour-golden.json", () => {
  it.each(golden.cases)("$name", ({ accounts, expected }) => {
    const uses = accounts.map((a) => ({ type: a.type as AccountType, color: a.color as AccountColor | null, archivedAt: a.archived ? 1 : null }));
    expect(autoAccountColor(uses)).toBe(expected);
  });
});
