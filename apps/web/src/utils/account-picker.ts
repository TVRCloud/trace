import { type Account, type AccountType, accountOwes } from "@trace/shared/accounts";
import { type Institution, institutionById } from "@trace/shared/institutions";
import { formatMoney } from "@trace/shared/money";

// What the account picker shows: who an account is (bank short name and last 4 digits), its balance, and the
// groups it sorts into. Pure, so every picker (new entry, transfer, recurring, review, filters) reads the same.

/** The fields the picker reads. `institution` is optional so this compiles before and after the API sends it. */
export type PickerAccount = Pick<Account, "id" | "name" | "type" | "color" | "balance" | "archivedAt" | "card" | "matchDigits"> & {
  institution?: string | null;
};

/** The bank or provider behind an account, or null when none is set or the id is unknown. */
export function accountInstitution(account: { institution?: string | null }): Institution | null {
  return institutionById(account.institution ?? null);
}

/** The digits that tell an account apart: the card's last 4, else the first digits bank messages match. */
export function accountDigits(account: Pick<Account, "card" | "matchDigits">): string | null {
  return account.card?.lastFour ?? account.matchDigits[0] ?? null;
}

/** The line under an account's name: "HDFC · •• 4321". Missing parts are left out; "" when both are. */
export function accountMeta(account: PickerAccount): string {
  const bank = accountInstitution(account)?.short;
  const digits = accountDigits(account);
  return [bank, digits ? `•• ${digits}` : null].filter(Boolean).join(" · ");
}

/** The balance as the picker shows it: what is owed reads positive on a card, as on the Accounts page. */
export function pickerBalance(account: Pick<Account, "type" | "balance">): string {
  return formatMoney(accountOwes(account) ? -account.balance : account.balance, { whole: true });
}

/** What a screen reader hears for an account: "HDFC Regalia, HDFC, ending 4321, ₹12,000 owed". */
export function accountSpokenLabel(account: PickerAccount): string {
  const bank = accountInstitution(account)?.short;
  const digits = accountDigits(account);
  const balance = `${pickerBalance(account)}${accountOwes(account) ? " owed" : ""}`;
  return [account.name, bank, digits ? `ending ${digits}` : null, balance].filter(Boolean).join(", ");
}

export type AccountGroupKey = "bank" | "cards" | "cash" | "other";

export const ACCOUNT_GROUP_LABELS: Record<AccountGroupKey, string> = {
  bank: "Bank accounts",
  cards: "Cards",
  cash: "Cash and wallets",
  other: "Other",
};

const GROUP_OF: Record<AccountType, AccountGroupKey> = {
  bank: "bank",
  savings: "bank",
  credit_card: "cards",
  cash: "cash",
  wallet: "cash",
  investment: "other",
};

const GROUP_ORDER: AccountGroupKey[] = ["bank", "cards", "cash", "other"];

/** Pickers show a search box from this many accounts up. */
export const PICKER_SEARCH_FROM = 7;

/** Whether an account matches every word typed, by name, bank (short or full) or digits. */
export function accountMatches(account: PickerAccount, query: string): boolean {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  if (!words.length) return true;
  const bank = accountInstitution(account);
  const text = [account.name, bank?.short, bank?.name, account.card?.lastFour, ...account.matchDigits].filter(Boolean).join(" ").toLowerCase();
  return words.every((w) => text.includes(w));
}

/**
 * Live accounts in the picker's groups (Bank accounts, Cards, Cash and wallets, Other), each in the person's own
 * order, empty groups left out. Archived accounts are hidden; `query` narrows by name, bank or digits.
 */
export function groupAccounts<A extends PickerAccount>(accounts: readonly A[], query = ""): { key: AccountGroupKey; label: string; accounts: A[] }[] {
  const byGroup = new Map<AccountGroupKey, A[]>();
  for (const a of accounts) {
    if (a.archivedAt !== null || !accountMatches(a, query)) continue;
    const key = GROUP_OF[a.type];
    byGroup.set(key, [...(byGroup.get(key) ?? []), a]);
  }
  return GROUP_ORDER.flatMap((key) => {
    const list = byGroup.get(key);
    return list?.length ? [{ key, label: ACCOUNT_GROUP_LABELS[key], accounts: list }] : [];
  });
}
