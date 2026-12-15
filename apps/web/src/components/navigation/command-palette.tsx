import { useState } from "react";
import { Command, CommandEmpty, CommandInput, CommandList } from "@/components/ui/command";
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "@/components/ui/dialog";
import { normalizeQuery } from "@/utils/palette-search";
import { ActionGroup } from "./command-palette/action-group";
import { MoneyGroups } from "./command-palette/money-groups";
import { PageGroups, SettingsGroup } from "./command-palette/page-groups";
import { TransactionResults } from "./command-palette/transaction-results";

function PaletteBody({ onClose }: { onClose: () => void }) {
  const [text, setText] = useState("");
  const run = (action: () => void) => () => {
    onClose();
    action();
  };
  const searching = normalizeQuery(text) !== "";
  return (
    // The palette filters by itself (`shouldFilter` off): live and money results must never be hidden by cmdk, and the group order stays as written.
    <Command className="rounded-lg bg-transparent" loop shouldFilter={false}>
      <CommandInput placeholder="Search pages, money and actions" value={text} onValueChange={setText} />
      <CommandList className="border-t border-line2 p-1">
        <CommandEmpty>Nothing matches that.</CommandEmpty>
        {searching ? (
          <>
            <TransactionResults text={text} run={run} />
            <MoneyGroups text={text} run={run} />
          </>
        ) : null}
        <ActionGroup text={text} run={run} />
        <PageGroups text={text} run={run} />
        <SettingsGroup text={text} run={run} />
      </CommandList>
    </Command>
  );
}

/**
 * The command palette (⌘K), loaded on first use. Empty: Actions, Pages, Settings. With text: Search (the transactions
 * search and live matches), your accounts, categories and bills, then the actions, pages and settings that match.
 * Pages come from the same list as the sidebar, so the two never differ.
 */
export function CommandPalette({ open, onOpenChange }: { open: boolean; onOpenChange: (open: boolean) => void }) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent showCloseButton={false} className="top-[18%] w-[min(100%-2rem,36rem)] translate-y-0 gap-0 overflow-hidden rounded-lg p-0 sm:max-w-[36rem]">
        <DialogTitle className="sr-only">Search</DialogTitle>
        <DialogDescription className="sr-only">Go to a page, find a payment, account or category, or do something. Type to search, arrow keys to move, Enter to choose.</DialogDescription>
        <PaletteBody onClose={() => onOpenChange(false)} />
      </DialogContent>
    </Dialog>
  );
}
