import type { Account } from "@trace/shared/accounts";
import { Archive, ArrowDown, ArrowUp, Pencil, RotateCcw, Trash2 } from "lucide-react";
import { ActionMenu, type ActionMenuEntry } from "@/components/ui/action-menu";
import { useCanWrite } from "@/hooks/use-can-write";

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
  const items: ActionMenuEntry[] = archived
    ? [{ icon: RotateCcw, label: "Restore", onSelect: () => actions.restore(account) }]
    : [
        { icon: Pencil, label: "Edit", onSelect: () => actions.edit(account) },
        ...(actions.move
          ? [
              { icon: ArrowUp, label: "Move up", onSelect: () => actions.move?.(account, -1) },
              { icon: ArrowDown, label: "Move down", onSelect: () => actions.move?.(account, 1) },
            ]
          : []),
        { icon: Archive, label: "Archive", onSelect: () => actions.archive(account) },
      ];
  if (!account.hasTransactions) {
    items.push({ icon: Trash2, label: "Delete", destructive: true, disabled: !canWrite, reason, onSelect: () => actions.remove(account) });
  }
  return <ActionMenu label={`More for ${account.name}`} items={items} />;
}
