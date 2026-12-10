import type { Account, AccountType } from "@trace/shared/accounts";
import { useState } from "react";
import type { DialogState } from "../components/account-dialog";
import type { RowActions } from "../components/account-row-menu";
import type { Confirm } from "../components/confirm-dialog";
import type { AccountFormValues } from "@trace/shared/account-form";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { useAccountActions } from "./use-account-actions";

/**
 * Everything a page needs to act on accounts: the add/edit dialog, the
 * confirm dialog and the row actions. Archive from a row is instant with
 * Undo; from the form, and delete always, it asks first (old app).
 */
export function useAccountControls(all: Account[]) {
  const actions = useAccountActions();
  const [dialog, setDialog] = useState<DialogState>(null);
  // Opening another account (or a new one) over a form with unsaved edits asks first.
  const gate = useUnsavedGate(!!dialog);
  const [confirm, setConfirm] = useState<Confirm>(null);

  const askDelete = (account: Account) =>
    setConfirm({
      title: `Delete ${account.name}?`,
      body: "No transaction uses it, so nothing else changes. This can't be undone.",
      action: "Delete",
      online: true,
      onConfirm: () => {
        setDialog(null);
        actions.remove(account);
      },
    });

  const askArchive = (account: Account) =>
    setConfirm({
      title: `Archive ${account.name}?`,
      body: "It leaves your account lists and net worth. Its history stays, and you can bring it back from Archived accounts.",
      action: "Archive",
      onConfirm: () => {
        setDialog(null);
        actions.archive(account);
      },
    });

  const move = (account: Account, by: -1 | 1) => {
    const live = all.filter((a) => a.archivedAt === null).map((a) => a.id);
    const from = live.indexOf(account.id);
    const to = from + by;
    if (from < 0 || to < 0 || to >= live.length) return;
    live.splice(to, 0, ...live.splice(from, 1));
    actions.reorder(live);
  };

  /** Puts one group's new order back into the full list's order. */
  const reorderGroup = (groupIds: string[]) => {
    const group = new Set(groupIds);
    const queue = [...groupIds];
    actions.reorder(all.map((a) => (group.has(a.id) ? queue.shift()! : a.id)));
  };

  const rowActions: RowActions = {
    edit: (account) => gate.ask(() => setDialog({ mode: "edit", account })),
    archive: actions.archive,
    restore: actions.restore,
    remove: askDelete,
    move,
  };

  return {
    dialog,
    gate,
    confirm,
    rowActions,
    add: (type: AccountType = "bank") => gate.ask(() => setDialog({ mode: "create", type })),
    edit: (account: Account) => gate.ask(() => setDialog({ mode: "edit", account })),
    /** "Couldn't save, tap to fix": reopens the form with what was queued. */
    fix: (entry: OutboxEntry) =>
      gate.ask(() => {
        const draft = entry.draft as AccountFormValues;
        const account = entry.kind === "account.update" ? all.find((a) => a.id === entry.entityId) : undefined;
        setDialog(
          account
            ? { mode: "edit", account, draft, outboxKey: entry.key }
            : { mode: "create", type: draft.type, draft, outboxKey: entry.key, createId: entry.entityId ?? undefined },
        );
      }),
    closeDialog: () => setDialog(null),
    closeConfirm: () => setConfirm(null),
    askArchive,
    askDelete,
    reorderGroup,
  };
}
