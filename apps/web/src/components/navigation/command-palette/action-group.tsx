import { useNavigate } from "@tanstack/react-router";
import { ArrowDownLeft, ArrowLeftRight, ArrowUpRight, Eye, EyeOff, LogOut, Monitor, Moon, Plus, SlidersHorizontal, Sun } from "lucide-react";
import type { ReactNode } from "react";
import { useShell } from "@/components/layout/shell-context";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useTheme } from "@/hooks/use-theme";
import { matchesQuery } from "@/utils/palette-search";
import { PaletteGroup, PaletteItem } from "./palette-item";

type Row = { id: string; icon: ReactNode; label: string; hint?: string; keywords?: string[]; onSelect: () => void };

/** The quick actions: New entry (and one per kind), Change my plan, hide balances, the theme and Sign out. */
export function ActionGroup({ text, run }: { text: string; run: (action: () => void) => () => void }) {
  const { openNewEntry, signOut } = useShell();
  const navigate = useNavigate();
  const { hidden, toggle } = useHideBalance();
  const { choice, setTheme } = useTheme();
  const rows: Row[] = [
    { id: "action:new-entry", icon: <Plus />, label: "New entry", hint: "Spent, received or moved", keywords: ["add", "create", "payment"], onSelect: () => openNewEntry() },
    { id: "action:new-expense", icon: <ArrowUpRight />, label: "New expense", keywords: ["add", "spend", "paid"], onSelect: () => openNewEntry({ type: "expense" }) },
    { id: "action:new-income", icon: <ArrowDownLeft />, label: "New income", keywords: ["add", "salary", "received"], onSelect: () => openNewEntry({ type: "income" }) },
    { id: "action:new-transfer", icon: <ArrowLeftRight />, label: "Move money", keywords: ["add", "transfer", "move", "between accounts"], onSelect: () => openNewEntry({ type: "transfer" }) },
    { id: "action:plan-setup", icon: <SlidersHorizontal />, label: "Change my plan", hint: "Take-home pay and the split", keywords: ["plan setup", "budget", "income", "savings"], onSelect: () => void navigate({ to: "/plan", search: { setup: 1 } }) },
    { id: "action:hide-balances", icon: hidden ? <Eye /> : <EyeOff />, label: hidden ? "Show balances" : "Hide balances", keywords: ["privacy", "mask", "amounts", "figures"], onSelect: toggle },
    { id: "action:theme-light", icon: <Sun />, label: "Light theme", hint: choice === "light" ? "Current" : undefined, keywords: ["appearance", "toggle"], onSelect: () => setTheme("light") },
    { id: "action:theme-dark", icon: <Moon />, label: "Dark theme", hint: choice === "dark" ? "Current" : undefined, keywords: ["appearance", "toggle"], onSelect: () => setTheme("dark") },
    { id: "action:theme-system", icon: <Monitor />, label: "System theme", hint: choice === "system" ? "Current" : "Follow the device", keywords: ["appearance", "toggle", "auto"], onSelect: () => setTheme("system") },
    { id: "action:sign-out", icon: <LogOut />, label: "Sign out", onSelect: signOut },
  ];
  const shown = rows.filter((r) => matchesQuery(text, r.label, r.hint, ...(r.keywords ?? [])));
  if (shown.length === 0) return null;
  return (
    <PaletteGroup heading="Actions">
      {shown.map((r) => (
        <PaletteItem key={r.id} id={r.id} icon={r.icon} label={r.label} hint={r.hint} onSelect={run(r.onSelect)} />
      ))}
    </PaletteGroup>
  );
}
