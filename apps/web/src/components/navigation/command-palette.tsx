import { useNavigate } from "@tanstack/react-router";
import { LogOut, Moon, Plus, Settings, SunMoon } from "lucide-react";
import type { ReactNode } from "react";
import { useShell } from "@/components/layout/shell-context";
import { Command, CommandEmpty, CommandGroup, CommandInput, CommandItem, CommandList } from "@/components/ui/command";
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "@/components/ui/dialog";
import { useTheme } from "@/hooks/use-theme";
import { navGroups } from "./nav-items";

function Item({ icon, label, hint, onSelect, keywords }: { icon: ReactNode; label: string; hint?: string; onSelect: () => void; keywords?: string[] }) {
  return (
    <CommandItem value={label} keywords={keywords} onSelect={onSelect}>
      <span className="grid size-5 shrink-0 place-items-center text-ink2 [&_svg]:size-5" aria-hidden="true">
        {icon}
      </span>
      <span className="min-w-0 flex-1 truncate">{label}</span>
      {hint ? <span className="truncate text-caption text-ink3">{hint}</span> : null}
    </CommandItem>
  );
}

/**
 * The command palette (⌘K), loaded on first use: every page and the quick actions (New entry, theme, sign out).
 * Pages come from the same list as the sidebar, so the two never differ.
 */
export function CommandPalette({ open, onOpenChange }: { open: boolean; onOpenChange: (open: boolean) => void }) {
  const { adminPermissions, isAdmin, openNewEntry, signOut } = useShell();
  const navigate = useNavigate();
  const { resolved, setTheme } = useTheme();
  const run = (action: () => void) => () => {
    onOpenChange(false);
    action();
  };
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent showCloseButton={false} className="top-[18%] w-[min(100%-2rem,36rem)] translate-y-0 gap-0 overflow-hidden rounded-lg p-0 sm:max-w-[36rem]">
        <DialogTitle className="sr-only">Search</DialogTitle>
        <DialogDescription className="sr-only">Go to a page or do something. Type to filter, arrow keys to move, Enter to choose.</DialogDescription>
        <Command className="rounded-lg bg-transparent" loop>
          <CommandInput placeholder="Search pages and actions" />
          <CommandList className="border-t border-line2 p-1">
            <CommandEmpty>Nothing matches that.</CommandEmpty>
            <CommandGroup heading="Actions" className="[&_[cmdk-group-heading]]:px-3 [&_[cmdk-group-heading]]:py-1.5 [&_[cmdk-group-heading]]:text-caption [&_[cmdk-group-heading]]:text-ink3">
              <Item icon={<Plus />} label="New entry" hint="Expense, income or transfer" keywords={["add", "create", "payment"]} onSelect={run(() => openNewEntry())} />
              <Item icon={resolved === "dark" ? <SunMoon /> : <Moon />} label="Toggle theme" hint={resolved === "dark" ? "Switch to light" : "Switch to dark"} keywords={["dark", "light", "appearance"]} onSelect={run(() => setTheme(resolved === "dark" ? "light" : "dark"))} />
              <Item icon={<LogOut />} label="Sign out" onSelect={run(signOut)} />
            </CommandGroup>
            {navGroups(isAdmin, adminPermissions).map((group) => (
              <CommandGroup key={group.id} heading={group.label} className="[&_[cmdk-group-heading]]:px-3 [&_[cmdk-group-heading]]:py-1.5 [&_[cmdk-group-heading]]:text-caption [&_[cmdk-group-heading]]:text-ink3">
                {group.items.map((item) => (
                  <Item key={item.to} icon={<item.icon />} label={item.label} hint={item.description} keywords={[group.label]} onSelect={run(() => void navigate({ to: item.to }))} />
                ))}
              </CommandGroup>
            ))}
            <CommandGroup heading="Account" className="[&_[cmdk-group-heading]]:px-3 [&_[cmdk-group-heading]]:py-1.5 [&_[cmdk-group-heading]]:text-caption [&_[cmdk-group-heading]]:text-ink3">
              <Item icon={<Settings />} label="Settings" hint="Profile, money, notifications" onSelect={run(() => void navigate({ to: "/settings" }))} />
            </CommandGroup>
          </CommandList>
        </Command>
      </DialogContent>
    </Dialog>
  );
}
