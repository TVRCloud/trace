import { ChartPie, type LucideIcon, ReceiptText, Wallet } from "lucide-react-native";

// The three tabs (original AppShell.tabs). Lucide has no filled pairs, so the
// selected state is a heavier stroke in `ink` instead of a filled glyph.

export type TabItem = { name: "index" | "activity" | "accounts"; href: "/" | "/activity" | "/accounts"; label: string; icon: LucideIcon };

export const TABS: readonly TabItem[] = [
  { name: "index", href: "/", label: "Overview", icon: ChartPie },
  { name: "activity", href: "/activity", label: "Transactions", icon: ReceiptText },
  { name: "accounts", href: "/accounts", label: "Accounts", icon: Wallet },
];

/** The tab that carries the Review count badge. */
export const BADGED_TAB: TabItem["name"] = "activity";
