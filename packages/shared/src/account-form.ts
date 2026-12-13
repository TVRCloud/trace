import { amountInputValue, parseAmount } from "./money";
import {
  type Account,
  type AccountColor,
  type AccountType,
  type CardDetails,
  type CardNetwork,
  type CreateAccountInput,
  type UpdateAccountInput,
  parseMatchDigits,
} from "./accounts";
import { createAccountSchema, updateAccountSchema } from "./accounts-schemas";
import type { InstitutionId } from "./institutions";

// The account form works in text (what people type); these turn it into API
// input and back. Rules and messages come from @trace/shared/accounts.

export type AccountFormValues = {
  name: string;
  type: AccountType;
  color: AccountColor | null;
  /** The bank or provider (ADR 0028 amendment), null when not known. Optional so forms written before it still compile. */
  institution?: InstitutionId | null;
  /** Rupees as typed. For a card: the amount owed, shown positive; or, with balanceMode "available", the credit available. */
  balance: string;
  /**
   * How a card's starting figure is typed: what is owed ("owed", the default), or the available credit
   * ("available"), from which owed = limit − available. Optional so drafts saved before it still read as "owed".
   */
  balanceMode?: CardBalanceMode;
  network: CardNetwork | null;
  nameOnCard: string;
  lastFour: string;
  creditLimit: string;
  /** Another credit card whose limit this card shares, or "" for a limit of its own (ADR 0028). */
  shareLimitWith: string;
  /** On a shared limit: the card comes on one bill with the line (its bill and due day) instead of its own. */
  billTogether: boolean;
  billDay: string;
  dueDay: string;
  matchDigits: string;
};

export type CardBalanceMode = "owed" | "available";

export type AccountFormField = keyof AccountFormValues;
export type FormErrors = Partial<Record<AccountFormField, string>>;

export function emptyAccountForm(type: AccountType = "bank"): AccountFormValues {
  return {
    name: "",
    type,
    color: null,
    institution: null,
    balance: "",
    balanceMode: "owed",
    network: null,
    nameOnCard: "",
    lastFour: "",
    creditLimit: "",
    shareLimitWith: "",
    billTogether: false,
    billDay: "",
    dueDay: "",
    matchDigits: "",
  };
}

/** The live credit card, other than [account], on the same credit line (the card a shared limit points at). */
export function limitSibling(account: Account, accounts: readonly Account[]): Account | undefined {
  const line = account.card?.creditLineId;
  return line ? accounts.find((a) => a.id !== account.id && a.archivedAt === null && a.card?.creditLineId === line) : undefined;
}

/** [accounts] is required: without it a shared limit would read as "its own" and an edit would split the card off. */
export function accountFormFrom(account: Account, accounts: readonly Account[]): AccountFormValues {
  const card = account.card;
  const sibling = limitSibling(account, accounts);
  const balance = account.type === "credit_card" ? -account.openingBalance : account.openingBalance;
  return {
    name: account.name,
    type: account.type,
    color: account.color,
    institution: account.institution ?? null,
    balance: amountInputValue(balance),
    balanceMode: "owed",
    network: card?.network ?? null,
    nameOnCard: card?.nameOnCard ?? "",
    lastFour: card?.lastFour ?? "",
    creditLimit: card?.creditLimit ? amountInputValue(card.creditLimit) : "",
    shareLimitWith: sibling?.id ?? "",
    billTogether: sibling ? (card?.billTogether ?? false) : false,
    billDay: card?.billDay ? String(card.billDay) : "",
    dueDay: card?.dueDay ? String(card.dueDay) : "",
    matchDigits: account.matchDigits.join(", "),
  };
}

const ISSUE_FIELDS: Record<string, AccountFormField> = {
  name: "name",
  openingBalance: "balance",
  institution: "institution",
  "card.network": "network",
  "card.nameOnCard": "nameOnCard",
  "card.lastFour": "lastFour",
  "card.creditLimit": "creditLimit",
  "card.shareLimitWith": "shareLimitWith",
  "card.billDay": "billDay",
  "card.dueDay": "dueDay",
};

/** Maps an API or schema issue path ("card.lastFour", "matchDigits.1") to the form field. */
export function fieldForIssue(path: string): AccountFormField | null {
  if (path.startsWith("matchDigits")) return "matchDigits";
  return ISSUE_FIELDS[path] ?? null;
}

const optionalDay = (text: string) => (text.trim() ? Number(text.trim()) : null);

type Parsed<T> = { ok: true; input: T } | { ok: false; errors: FormErrors };

/** Whether the card's starting figure is typed as available credit (only on a card, and never on a shared limit). */
export function typesAvailable(values: Pick<AccountFormValues, "type" | "balanceMode">): boolean {
  return values.type === "credit_card" && values.balanceMode === "available";
}

/**
 * What a card owes at the start, in paise, from the form: the amount typed, or the limit less the available
 * credit typed. An error (for the balance field) when it can't be worked out; null amounts when nothing is typed.
 */
export function cardStartOwed(values: AccountFormValues): { owed: number; limit: number | null } | { error: string } {
  const typed = values.balance.trim() ? parseAmount(values.balance) : 0;
  if (typed === null) return { error: "Enter an amount, like 2500 or 2500.50." };
  const limit = values.creditLimit.trim() ? parseAmount(values.creditLimit) : null;
  if (!typesAvailable(values)) return { owed: typed, limit };
  // The line's other cards use the shared limit too, so the form can't tell this card's part: the form turns the switch off there.
  if (values.shareLimitWith) return { error: "On a shared limit, enter the amount you owe on this card instead." };
  if (!limit) return { error: "Add the card's credit limit to work out what you owe from what's available." };
  if (!values.balance.trim()) return { error: "Enter the credit available on the card, like 27500." };
  if (typed < 0) return { error: "Available credit can't be below zero." };
  if (typed > limit) return { error: "Available credit can't be more than the credit limit." };
  return { owed: limit - typed, limit };
}

/**
 * The form with a card's starting figure typed the other way: the amount moves across (owed to available is
 * limit − owed, and back) when both parse and the limit is known, else the field keeps what was typed.
 */
export function switchBalanceMode(values: AccountFormValues, mode: CardBalanceMode): AccountFormValues {
  const from = values.balanceMode ?? "owed";
  if (from === mode) return values;
  // Nothing typed owes nothing (all of the limit is available); nothing typed as available is not known yet.
  const typed = values.balance.trim() ? parseAmount(values.balance) : from === "owed" ? 0 : null;
  const limit = values.creditLimit.trim() ? parseAmount(values.creditLimit) : null;
  if (typed === null || !limit) return { ...values, balanceMode: mode };
  const next = limit - typed;
  return { ...values, balanceMode: mode, balance: next >= 0 ? amountInputValue(next) : values.balance };
}

function readCommon(values: AccountFormValues): Parsed<Omit<CreateAccountInput, "id" | "type" | "card"> & { card: CardDetails | null }> {
  const errors: FormErrors = {};
  const isCard = values.type === "credit_card";
  const limit = values.creditLimit.trim() ? parseAmount(values.creditLimit) : null;
  if (values.creditLimit.trim() && limit === null) errors.creditLimit = "Enter the credit limit as an amount, like 150000.";
  const start = isCard && !errors.creditLimit ? cardStartOwed(values) : null;
  const typed = values.balance.trim() ? parseAmount(values.balance) : 0;
  if (start && "error" in start) errors.balance = start.error;
  else if (typed === null) errors.balance = "Enter an amount, like 2500 or 2500.50.";
  if (Object.keys(errors).length) return { ok: false, errors };
  const owed = start && !("error" in start) ? start.owed : (typed ?? 0);
  return {
    ok: true,
    input: {
      name: values.name,
      // A card's balance is what's owed: stored below zero (ADR 0024).
      openingBalance: isCard ? -owed || 0 : (typed ?? 0),
      color: values.color,
      institution: values.institution ?? null,
      card: isCard
        ? {
            network: values.network,
            nameOnCard: values.nameOnCard.trim() || null,
            lastFour: values.lastFour.trim() || null,
            creditLimit: limit,
            billDay: optionalDay(values.billDay),
            dueDay: optionalDay(values.dueDay),
            shareLimitWith: values.shareLimitWith || null,
            billTogether: values.shareLimitWith ? values.billTogether : false,
          }
        : null,
      matchDigits: isCard ? [] : parseMatchDigits(values.matchDigits),
    },
  };
}

/** The card as the form would send it unchanged, to tell whether the person touched any card field. */
function cardInputOf(values: AccountFormValues) {
  const parsed = readCommon(values);
  return parsed.ok ? parsed.input.card : null;
}

function issuesToErrors(issues: readonly { path: PropertyKey[]; message: string }[]): FormErrors {
  const errors: FormErrors = {};
  for (const issue of issues) {
    const field = fieldForIssue(issue.path.join("."));
    if (field && !errors[field]) errors[field] = issue.message;
  }
  return errors;
}

export function toCreateInput(values: AccountFormValues, id: string): Parsed<CreateAccountInput> {
  const common = readCommon(values);
  if (!common.ok) return common;
  const input = { ...common.input, id, type: values.type };
  const result = createAccountSchema.safeParse(input);
  return result.success ? { ok: true, input } : { ok: false, errors: issuesToErrors(result.error.issues) };
}

/** Only what changed, so an edit never overwrites more than the person touched. */
export function toUpdateInput(
  values: AccountFormValues,
  account: Account,
  accounts: readonly Account[],
): Parsed<UpdateAccountInput> | { ok: true; input: null } {
  const common = readCommon(values);
  if (!common.ok) return common;
  const next = common.input;
  const input: UpdateAccountInput = {};
  if (next.name?.trim() !== account.name) input.name = next.name;
  if (next.openingBalance !== account.openingBalance) input.openingBalance = next.openingBalance;
  if (next.color !== account.color) input.color = next.color ?? null;
  // A form that does not show the bank yet (institution left out) never clears it.
  if (values.institution !== undefined && (next.institution ?? null) !== (account.institution ?? null)) {
    input.institution = next.institution ?? null;
  }
  if (account.type === "credit_card" && JSON.stringify(next.card) !== JSON.stringify(cardInputOf(accountFormFrom(account, accounts)))) {
    input.card = next.card ?? null;
  }
  if (account.type !== "credit_card" && [...(next.matchDigits ?? [])].sort().join() !== account.matchDigits.join()) {
    input.matchDigits = next.matchDigits ?? [];
  }
  if (Object.keys(input).length === 0) return { ok: true, input: null };
  const result = updateAccountSchema.safeParse(input);
  return result.success ? { ok: true, input } : { ok: false, errors: issuesToErrors(result.error.issues) };
}
