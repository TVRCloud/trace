import { ChartPie, ListChecks, type LucideIcon, ReceiptText, ShieldCheck, Target, Wallet } from "lucide-react";

// Every navigation destination, defined once: the sidebar (desktop), the
// bottom tab bar (phone-sized windows) and page titles all read from here.
// Same three tabs as the mobile app (Overview, Transactions, Accounts), with
// Review and Plan as secondary sections.

export type NavPath = "/overview" | "/transactions" | "/accounts" | "/review" | "/plan" | "/settings" | "/admin";

export type NavItem = { to: NavPath; label: string; icon: LucideIcon; description: string };

export const TAB_ITEMS: readonly NavItem[] = [
  { to: "/overview", label: "Overview", icon: ChartPie, description: "Your money at a glance" },
  { to: "/transactions", label: "Transactions", icon: ReceiptText, description: "Every payment, by day" },
  { to: "/accounts", label: "Accounts", icon: Wallet, description: "Banks, cards, cash and wallets" },
];

export const TOOL_ITEMS: readonly NavItem[] = [
  { to: "/review", label: "Review", icon: ListChecks, description: "Confirm what Trace captured" },
  { to: "/plan", label: "Plan", icon: Target, description: "Budgets, goals and bills" },
];

/** Shown only to admins (role from the database); the admin area and API check again (ADR 0021). */
export const ADMIN_ITEMS: readonly NavItem[] = [
  { to: "/admin", label: "Admin", icon: ShieldCheck, description: "App controls and activity" },
];

/** Where signed-in people land. */
export const HOME_PATH: NavPath = "/overview";
