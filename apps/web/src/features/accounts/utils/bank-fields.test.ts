import type { Account } from "@trace/shared/accounts";
import { describe, expect, it } from "vitest";
import { accountFormFrom, toUpdateInput } from "@trace/shared/account-form";
import { bankOf, emptyFormState, formStateFrom, pickInstitution, renameAccount, shareLimitError, shareQuestion, toFormState, toFormValues } from "./bank-fields";

const card = (id: string, institution: Account["institution"], over: Partial<Account> = {}): Account => ({
  id,
  name: id,
  type: "credit_card",
  openingBalance: 0,
  balance: 0,
  color: null,
  institution,
  sortOrder: 0,
  archivedAt: null,
  createdAt: 0,
  updatedAt: 0,
  hasTransactions: false,
  card: { network: null, nameOnCard: null, lastFour: null, creditLimit: null, billDay: null, dueDay: null, creditLineId: id, billTogether: false },
  matchDigits: [],
  ...over,
});

const accounts = [card("hdfc-1", "hdfc"), card("hdfc-2", "hdfc"), card("icici-1", "icici"), card("old", null), card("gone", "hdfc", { archivedAt: 1 })];

describe("the bank guess", () => {
  it("guesses the bank from the name on a new account until the person picks one", () => {
    let s = renameAccount(emptyFormState("credit_card"), "HDFC Regalia");
    expect(s.institution).toBe("hdfc");
    s = pickInstitution(s, null);
    s = renameAccount(s, "ICICI Amazon");
    expect(s.institution).toBeNull();
  });
  it("never changes a saved account's bank on rename, even when it is none", () => {
    const saved = card("old", null, { name: "Old card" });
    const s = renameAccount(formStateFrom(saved, [saved]), "HDFC Regalia", [saved], saved.id);
    expect(s.institution).toBeNull();
    expect(s.institutionPicked).toBe(true);
  });
  it("drops a chosen partner card of another bank when the bank changes", () => {
    const s = { ...emptyFormState("credit_card"), institution: "hdfc" as const, sharesLimit: true, shareLimitWith: "hdfc-1", billTogether: true, creditLimit: "90000" };
    expect(pickInstitution(s, "icici", accounts)).toMatchObject({ shareLimitWith: "", billTogether: false, creditLimit: "90000" });
    expect(pickInstitution(s, "hdfc", accounts).shareLimitWith).toBe("hdfc-1");
  });
});

describe("shareQuestion", () => {
  it("lists only live cards of the chosen bank (and cards with no bank), never itself", () => {
    const q = shareQuestion({ institution: "hdfc", shareLimitWith: "" }, accounts, "hdfc-1");
    expect(q.partners.map((a) => a.id)).toEqual(["hdfc-2", "old"]);
    expect(q).toMatchObject({ show: true, bankHint: false });
  });
  it("lists every live card when no bank is set, with a hint to pick the bank", () => {
    const q = shareQuestion({ institution: null, shareLimitWith: "" }, accounts, null);
    expect(q.partners.map((a) => a.id)).toEqual(["hdfc-1", "hdfc-2", "icici-1", "old"]);
    expect(q).toMatchObject({ show: true, bankHint: true });
  });
  it("is hidden when no other card exists", () => {
    expect(shareQuestion({ institution: "hdfc", shareLimitWith: "" }, [card("me", "hdfc")], "me").show).toBe(false);
  });
  it("keeps an existing partner of another bank listed so an older pair is not split unseen", () => {
    const q = shareQuestion({ institution: "hdfc", shareLimitWith: "icici-1" }, accounts, "hdfc-1");
    expect(q.partners.map((a) => a.id)).toContain("icici-1");
  });
});

describe("saving", () => {
  it("asks for a card after a yes with none chosen, with or without a bank", () => {
    const s = { ...emptyFormState("credit_card"), institution: "hdfc" as const, sharesLimit: true };
    expect(shareLimitError(s, accounts, null)).toBe("Pick the card it shares its limit with.");
    expect(shareLimitError({ ...s, institution: null }, accounts, null)).toBe("Pick the card it shares its limit with.");
    expect(shareLimitError({ ...s, shareLimitWith: "hdfc-1" }, accounts, null)).toBeUndefined();
  });
  it("sends no bank for cash and no shared limit after a no", () => {
    expect(toFormValues({ ...emptyFormState("cash"), institution: "hdfc" }).institution).toBeNull();
    const values = toFormValues({ ...emptyFormState("credit_card"), sharesLimit: false, shareLimitWith: "hdfc-1", billTogether: true });
    expect(values).toMatchObject({ shareLimitWith: "", billTogether: false });
    expect(values).not.toHaveProperty("sharesLimit");
  });
  it("reads an older draft without the extra fields", () => {
    const { institutionPicked: _p, sharesLimit: _s, ...old } = { ...emptyFormState("credit_card"), institution: "hdfc" as const, shareLimitWith: "hdfc-1" };
    expect(toFormState(old)).toMatchObject({ institutionPicked: true, sharesLimit: true });
  });
  it("keeps the saved bank when a draft from before the bank field is reopened", () => {
    const saved = card("hdfc-1", "hdfc", { name: "Regalia" });
    const { institution: _i, ...draft } = accountFormFrom(saved, accounts);
    const state = toFormState({ ...draft, name: "Regalia Gold" }, saved);
    expect(state.institution).toBeUndefined();
    expect(bankOf(state, saved)).toBe("hdfc");
    const parsed = toUpdateInput(toFormValues(state), saved, accounts);
    expect(parsed.ok && parsed.input).toEqual({ name: "Regalia Gold" });
  });
});
