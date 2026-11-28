import { type Account, type AccountType, accountColor } from "@trace/shared/accounts";
import { cardFaces, fixed, rowColors } from "@trace/ui-tokens";
import { Banknote, CreditCard, Landmark, type LucideIcon, PiggyBank, TrendingUp, Wallet } from "lucide-react-native";
import { mixHex } from "@/utils/mix-hex";

/** One icon per account type (old accountIcon). */
export const ACCOUNT_ICONS: Record<AccountType, LucideIcon> = {
  bank: Landmark,
  cash: Banknote,
  wallet: Wallet,
  savings: PiggyBank,
  investment: TrendingUp,
  credit_card: CreditCard,
};

/** The account's colour as a hex value: its own, else its type's. */
export function accountHex(account: Pick<Account, "type" | "color">): string {
  return rowColors[accountColor(account)];
}

/** A card face's two colours (old AccountCard): the person's colour, else the network's, else the type's. */
export function faceColors(account: Pick<Account, "type" | "color" | "card">): readonly [string, string] {
  if (account.color) {
    const base = rowColors[account.color];
    return [mixHex(base, fixed.white, 0.12), mixHex(base, fixed.nearBlack, 0.5)];
  }
  const network = account.type === "credit_card" && account.card?.network ? cardFaces.network[account.card.network] : null;
  return network ?? cardFaces.type[account.type];
}

/** Bank, savings and cards are plastic: chip and contactless mark instead of the type icon. */
export function isPlastic(type: AccountType): boolean {
  return type === "credit_card" || type === "bank" || type === "savings";
}
