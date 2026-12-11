import { type AccountFormValues, accountFormFrom, emptyAccountForm } from "@trace/shared/account-form";
import { type Account, type AccountType, shareableCards } from "@trace/shared/accounts";
import { INSTITUTIONS, type InstitutionId, guessInstitution } from "@trace/shared/institutions";

// The account form's bank and shared-limit choices (ADR 0028 amendment), on top of the shared form values.

/**
 * The form's values, plus whether the bank was chosen by hand and the yes or no to a shared limit. `institution`
 * is undefined when a draft or queued save from before the bank field is reopened: the saved bank then shows and
 * an edit leaves it alone (toUpdateInput sends no `institution`).
 */
export type AccountFormState = AccountFormValues & {
  /** True once the bank is settled (picked by hand, or the account already exists): the name stops guessing it. */
  institutionPicked: boolean;
  /** The explicit yes or no to "Shares its limit with another card". */
  sharesLimit: boolean;
  /** "Counts as savings" (ADR 0036); undefined until touched, meaning as saved (or the type's default for a new one). */
  countsAsSavings?: boolean;
};

/** Account types with a bank or provider behind them, so the form asks for it. Cash and investments have none. */
export const BANK_TYPES: readonly AccountType[] = ["bank", "savings", "credit_card", "wallet"];
export const hasBank = (type: AccountType) => BANK_TYPES.includes(type);

/** A known institution id, or null (unknown ids, and the picker's "none", read as none). */
export function toInstitutionId(id: string | null | undefined): InstitutionId | null {
  return INSTITUTIONS.find((i) => i.id === id)?.id ?? null;
}

/**
 * Form state from plain form values (a new form, a saved account, a draft or a queued save that may predate the
 * extra fields). `saved` is the account being edited: its bank counts as settled, so a rename never changes it.
 * A card already on a shared line starts at yes.
 */
export function toFormState(
  values: AccountFormValues & Partial<Pick<AccountFormState, "institutionPicked" | "sharesLimit">>,
  saved: Account | null = null,
): AccountFormState {
  const institution = values.institution === undefined ? undefined : toInstitutionId(values.institution);
  return {
    ...values,
    balanceMode: values.balanceMode ?? "owed",
    institution,
    institutionPicked: saved !== null || (values.institutionPicked ?? institution != null),
    sharesLimit: values.sharesLimit ?? values.shareLimitWith !== "",
  };
}

export const emptyFormState = (type: AccountType) => toFormState(emptyAccountForm(type));
export const formStateFrom = (account: Account, accounts: readonly Account[]) => toFormState(accountFormFrom(account, accounts), account);

/** The bank the form stands for: the one in the form, else (a draft without it) the saved account's. */
export function bankOf(state: Pick<AccountFormState, "institution">, saved: Pick<Account, "institution"> | null | undefined): InstitutionId | null {
  return state.institution === undefined ? toInstitutionId(saved?.institution) : state.institution;
}

const savedOf = (accounts: readonly Account[], selfId: string | null) => (selfId ? accounts.find((a) => a.id === selfId) : undefined);

/**
 * Whether to ask "Shares its limit with another card", and which cards to list: shareableCards for the card's
 * bank (any card when the bank is not set, as the API allows), plus the card it already shares with so an older
 * pair never drops silently. Hidden when the list is empty. `bankHint`: no bank, so the list is not narrowed.
 */
export function shareQuestion(state: Pick<AccountFormState, "institution" | "shareLimitWith">, accounts: readonly Account[], selfId: string | null) {
  const bank = bankOf(state, savedOf(accounts, selfId));
  const eligible = shareableCards(accounts, selfId, bank);
  const current = state.shareLimitWith ? accounts.find((a) => a.id === state.shareLimitWith) : undefined;
  const partners = current && !eligible.includes(current) ? [current, ...eligible] : eligible;
  return { show: partners.length > 0, partners, bankHint: bank === null };
}

/**
 * Drops a chosen partner card of another bank (the bank changed under it). The limit field keeps the shared
 * line's limit, so the card starts its own limit from the one it had.
 */
function keepValidPartner(state: AccountFormState, accounts: readonly Account[], selfId: string | null): AccountFormState {
  const bank = bankOf(state, savedOf(accounts, selfId));
  if (!state.shareLimitWith || bank === null) return state;
  const partner = accounts.find((a) => a.id === state.shareLimitWith);
  const partnerBank = toInstitutionId(partner?.institution);
  if (!partner || partnerBank === null || partnerBank === bank) return state;
  return { ...state, shareLimitWith: "", billTogether: false };
}

/** A new name. Only on a new account, and until the person picks a bank, it guesses the bank ("HDFC Regalia" is HDFC). */
export function renameAccount(state: AccountFormState, name: string, accounts: readonly Account[] = [], selfId: string | null = null): AccountFormState {
  if (state.institutionPicked || selfId !== null) return { ...state, name };
  return keepValidPartner({ ...state, name, institution: guessInstitution(name) }, accounts, selfId);
}

/** The person's own bank choice (null: "None or other"); from now on the name no longer changes it. */
export function pickInstitution(state: AccountFormState, institution: InstitutionId | null, accounts: readonly Account[] = [], selfId: string | null = null): AccountFormState {
  return keepValidPartner({ ...state, institution, institutionPicked: true }, accounts, selfId);
}

/** The error for a yes with no card chosen, or undefined (also when the question is not asked). */
export function shareLimitError(state: AccountFormState, accounts: readonly Account[], selfId: string | null): string | undefined {
  if (state.type !== "credit_card" || !state.sharesLimit || state.shareLimitWith) return undefined;
  if (!shareQuestion(state, accounts, selfId).show) return undefined;
  return "Pick the card it shares its limit with.";
}

/**
 * The values the shared form helpers turn into API input: no bank for cash or investments, an untouched bank
 * (undefined) kept undefined so an edit leaves it alone, and no limit share after a no.
 */
export function toFormValues(state: AccountFormState): AccountFormValues {
  const { institutionPicked: _picked, sharesLimit, ...values } = state;
  const noShare = state.type === "credit_card" && !sharesLimit;
  return {
    ...values,
    institution: hasBank(state.type) ? state.institution : null,
    shareLimitWith: noShare ? "" : values.shareLimitWith,
    billTogether: noShare ? false : values.billTogether,
  };
}
