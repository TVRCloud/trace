import { amountInputValue, parseAmount } from "./money";
import {
  type Account,
  type AccountColor,
  type AccountType,
  type CardNetwork,
  type CreateAccountInput,
  type UpdateAccountInput,
  createAccountSchema,
  parseMatchDigits,
  updateAccountSchema,
} from "./accounts";

// The account form works in text (what people type); these turn it into API
// input and back. Rules and messages come from @trace/shared/accounts.

export type AccountFormValues = {
  name: string;
  type: AccountType;
  color: AccountColor | null;
  /** Rupees as typed. For a card: the amount owed, shown positive. */
  balance: string;
  network: CardNetwork | null;
  nameOnCard: string;
  lastFour: string;
  creditLimit: string;
  billDay: string;
  dueDay: string;
  matchDigits: string;
};

export type AccountFormField = keyof AccountFormValues;
export type FormErrors = Partial<Record<AccountFormField, string>>;

export function emptyAccountForm(type: AccountType = "bank"): AccountFormValues {
  return {
    name: "",
    type,
    color: null,
    balance: "",
    network: null,
    nameOnCard: "",
    lastFour: "",
    creditLimit: "",
    billDay: "",
    dueDay: "",
    matchDigits: "",
  };
}

export function accountFormFrom(account: Account): AccountFormValues {
  const card = account.card;
  const balance = account.type === "credit_card" ? -account.openingBalance : account.openingBalance;
  return {
    name: account.name,
    type: account.type,
    color: account.color,
    balance: amountInputValue(balance),
    network: card?.network ?? null,
    nameOnCard: card?.nameOnCard ?? "",
    lastFour: card?.lastFour ?? "",
    creditLimit: card?.creditLimit ? amountInputValue(card.creditLimit) : "",
    billDay: card?.billDay ? String(card.billDay) : "",
    dueDay: card?.dueDay ? String(card.dueDay) : "",
    matchDigits: account.matchDigits.join(", "),
  };
}

const ISSUE_FIELDS: Record<string, AccountFormField> = {
  name: "name",
  openingBalance: "balance",
  "card.network": "network",
  "card.nameOnCard": "nameOnCard",
  "card.lastFour": "lastFour",
  "card.creditLimit": "creditLimit",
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

function readCommon(values: AccountFormValues): Parsed<Omit<CreateAccountInput, "id" | "type">> {
  const errors: FormErrors = {};
  const typed = values.balance.trim() ? parseAmount(values.balance) : 0;
  if (typed === null) errors.balance = "Enter an amount, like 2500 or 2500.50.";
  const limit = values.creditLimit.trim() ? parseAmount(values.creditLimit) : null;
  if (values.creditLimit.trim() && limit === null) errors.creditLimit = "Enter the credit limit as an amount, like 150000.";
  if (Object.keys(errors).length) return { ok: false, errors };
  const isCard = values.type === "credit_card";
  return {
    ok: true,
    input: {
      name: values.name,
      // A card's balance is what's owed: stored below zero (ADR 0024).
      openingBalance: isCard ? -(typed ?? 0) : (typed ?? 0),
      color: values.color,
      card: isCard
        ? {
            network: values.network,
            nameOnCard: values.nameOnCard.trim() || null,
            lastFour: values.lastFour.trim() || null,
            creditLimit: limit,
            billDay: optionalDay(values.billDay),
            dueDay: optionalDay(values.dueDay),
          }
        : null,
      matchDigits: isCard ? [] : parseMatchDigits(values.matchDigits),
    },
  };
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
export function toUpdateInput(values: AccountFormValues, account: Account): Parsed<UpdateAccountInput> | { ok: true; input: null } {
  const common = readCommon(values);
  if (!common.ok) return common;
  const next = common.input;
  const input: UpdateAccountInput = {};
  if (next.name?.trim() !== account.name) input.name = next.name;
  if (next.openingBalance !== account.openingBalance) input.openingBalance = next.openingBalance;
  if (next.color !== account.color) input.color = next.color ?? null;
  if (account.type === "credit_card" && JSON.stringify(next.card) !== JSON.stringify(account.card)) input.card = next.card ?? null;
  if (account.type !== "credit_card" && [...(next.matchDigits ?? [])].sort().join() !== account.matchDigits.join()) {
    input.matchDigits = next.matchDigits ?? [];
  }
  if (Object.keys(input).length === 0) return { ok: true, input: null };
  const result = updateAccountSchema.safeParse(input);
  return result.success ? { ok: true, input } : { ok: false, errors: issuesToErrors(result.error.issues) };
}
