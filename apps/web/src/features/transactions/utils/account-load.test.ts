import { describe, expect, it } from "vitest";
import { accountsLoad, missingAccountText } from "./account-load";

describe("accountsLoad", () => {
  it("is loading until the list answers, error when it failed without data, ready with data", () => {
    expect(accountsLoad({ data: undefined, isError: false })).toBe("loading");
    expect(accountsLoad({ data: undefined, isError: true })).toBe("error");
    expect(accountsLoad({ data: [], isError: false })).toBe("ready");
    expect(accountsLoad({ data: [], isError: true })).toBe("ready");
  });
});

describe("missingAccountText", () => {
  it("says deleted only when the accounts loaded", () => {
    expect(missingAccountText("loading")).toBe("Loading account");
    expect(missingAccountText("error")).toBe("Account");
    expect(missingAccountText("ready")).toBe("An account that was deleted");
  });
});
