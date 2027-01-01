import { describe, expect, it } from "vitest";
import { emptyFormState, pickInstitution, renameAccount } from "./bank-fields";
import { bankNote, hasHiddenError, hiddenFieldsFilled } from "./more-details";

const blank = emptyFormState("bank");

describe("hasHiddenError", () => {
  it("is true only for a field under More details", () => {
    expect(hasHiddenError({})).toBe(false);
    expect(hasHiddenError({ name: "x", balance: "x", creditLimit: "x" })).toBe(false);
    expect(hasHiddenError({ matchDigits: "x" })).toBe(true);
    expect(hasHiddenError({ shareLimitWith: "x" })).toBe(true);
    expect(hasHiddenError({ dueDay: undefined })).toBe(false);
  });
});

describe("hiddenFieldsFilled", () => {
  it("ignores the name, the balance and a bank guessed from the name", () => {
    expect(hiddenFieldsFilled({ ...renameAccount(blank, "HDFC savings"), balance: "500" }, blank)).toBe(false);
  });
  it("sees what the person put under More details", () => {
    expect(hiddenFieldsFilled({ ...blank, matchDigits: "1234" }, blank)).toBe(true);
    expect(hiddenFieldsFilled({ ...blank, countsAsSavings: false }, blank)).toBe(true);
    expect(hiddenFieldsFilled(pickInstitution(blank, null), blank)).toBe(true);
    expect(hiddenFieldsFilled({ ...emptyFormState("credit_card"), dueDay: "5" }, emptyFormState("credit_card"))).toBe(true);
  });
});

describe("bankNote", () => {
  it("says the bank, and when the name gave it", () => {
    expect(bankNote(blank)).toBeUndefined();
    expect(bankNote(renameAccount(blank, "HDFC savings"))).toBe("Bank: HDFC, from the name");
    expect(bankNote(pickInstitution(blank, "hdfc"))).toBe("Bank: HDFC");
    expect(bankNote({ ...renameAccount(blank, "HDFC cash"), type: "cash" })).toBeUndefined();
  });
});
