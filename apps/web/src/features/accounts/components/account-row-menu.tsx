import type { Account } from "@trace/shared/accounts";
import { Archive, ArrowDown, ArrowUp, Ellipsis, Pencil, RotateCcw, Trash2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { useCanWrite } from "@/hooks/use-can-write";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";

export type RowActions = {
  edit: (account: Account) => void;
  archive: (account: Account) => void;
  restore: (account: Account) => void;
  remove: (account: Account) => void;
  /** Keyboard-friendly reordering (drag does the same with a mouse). */
  move?: (account: Account, by: -1 | 1) => void;
};

/** Everything you can do to an account from the list. Delete shows only when no transaction uses it. */
export function AccountRowMenu({ account, actions }: { account: Account; actions: RowActions }) {
  const archived = account.archivedAt !== null;
  // A delete is never queued (states.md section 4): offline it waits, with the reason.
  const { canWrite, reason } = useCanWrite("delete an account");
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <Button variant="ghost" size="icon-sm" aria-label={`More for ${account.name}`} className="shrink-0 text-ink2">
          <Ellipsis />
        </Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end">
        {archived ? (
          <DropdownMenuItem onSelect={() => actions.restore(account)}>
            <RotateCcw /> Restore
          </DropdownMenuItem>
        ) : (
          <>
            <DropdownMenuItem onSelect={() => actions.edit(account)}>
              <Pencil /> Edit
            </DropdownMenuItem>
            {actions.move ? (
              <>
                <DropdownMenuItem onSelect={() => actions.move?.(account, -1)}>
                  <ArrowUp /> Move up
                </DropdownMenuItem>
                <DropdownMenuItem onSelect={() => actions.move?.(account, 1)}>
                  <ArrowDown /> Move down
                </DropdownMenuItem>
              </>
            ) : null}
            <DropdownMenuItem onSelect={() => actions.archive(account)}>
              <Archive /> Archive
            </DropdownMenuItem>
          </>
        )}
        {account.hasTransactions ? null : (
          <>
            <DropdownMenuSeparator />
            <DropdownMenuItem variant="destructive" disabled={!canWrite} onSelect={() => actions.remove(account)}>
              <Trash2 /> Delete
            </DropdownMenuItem>
            {reason ? <p className="max-w-[16rem] px-2 pb-1.5 text-caption text-ink2">{reason}</p> : null}
          </>
        )}
      </DropdownMenuContent>
    </DropdownMenu>
  );
}
