import { ChartPie, type LucideIcon, ReceiptText, Target, Wallet } from "lucide-react";

// Every navigation destination, defined once: the sidebar (desktop), the
// bottom tab bar (phone-sized windows) and page titles all read from here.
// Four destinations (ADR 0037): Home, Transactions, Plan, Accounts. Review is
// reached from the Transactions banner; Settings and Admin from the user menu.

export type NavPath = "/overview" | "/transactions" | "/plan" | "/accounts";

export type NavItem = { to: NavPath; label: string; icon: LucideIcon; description: string };

export const NAV_ITEMS: readonly NavItem[] = [
  { to: "/overview", label: "Home", icon: ChartPie, description: "Today at a glance" },
  { to: "/transactions", label: "Transactions", icon: ReceiptText, description: "Every payment, by day" },
  { to: "/plan", label: "Plan", icon: Target, description: "Budgets, bills and the month ahead" },
  { to: "/accounts", label: "Accounts", icon: Wallet, description: "Banks, cards, cash and wallets" },
];
