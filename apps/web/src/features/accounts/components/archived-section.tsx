import type { Account } from "@trace/shared/accounts";
import { ChevronDown } from "lucide-react";
import { useState } from "react";
import { Card } from "@/components/layout/card";
import { cn } from "@/lib/utils";
import { AccountRow } from "./account-row";
import type { RowActions } from "./account-row-menu";

/** Folded list of archived accounts with their count; open one to bring it back (old app). */
export function ArchivedSection({ accounts, actions, startOpen = false }: { accounts: Account[]; actions: RowActions; startOpen?: boolean }) {
  const [open, setOpen] = useState(startOpen);
  if (!accounts.length) return null;
  return (
    <Card padding="list">
      <button
        type="button"
        aria-expanded={open}
        onClick={() => setOpen((v) => !v)}
        className="flex min-h-13 w-full items-center justify-between gap-3 rounded-lg px-3 text-headline outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
      >
        <span>
          Archived accounts <span className="tabular text-ink2">({accounts.length})</span>
        </span>
        <ChevronDown className={cn("size-5 text-ink2 transition-transform", open && "rotate-180")} aria-hidden="true" />
      </button>
      {open ? (
        <>
          <ul className="flex flex-col opacity-80">
            {accounts.map((account) => (
              <AccountRow key={account.id} account={account} actions={actions} />
            ))}
          </ul>
          <p className="px-3 pt-1 pb-2 text-footnote text-ink2">
            Archived accounts keep their history and don't count in net worth. Restore one to bring it back.
          </p>
        </>
      ) : null}
    </Card>
  );
}
