import { useState } from "react";
import type { Account } from "@trace/shared/accounts";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { AccountForm, type DialogState, accountTitle } from "./account-form";

export type { DialogState } from "./account-form";

/** Add or edit an account in a dialog (a bottom sheet on a phone); closing with unsaved edits asks first. */
export function AccountDialog({
  state,
  onClose,
  onArchive,
  onDelete,
}: {
  state: DialogState;
  onClose: () => void;
  onArchive: (account: Account) => void;
  onDelete: (account: Account) => void;
}) {
  const [unsaved, setUnsaved] = useState(false);
  return (
    <DetailDialog open={!!state} title={state ? accountTitle(state) : ""} description="Name the account, pick its type and colour, and add its balance." onClose={onClose} unsaved={unsaved}>
      {state ? <AccountForm state={state} onClose={onClose} onArchive={onArchive} onDelete={onDelete} onDirtyChange={setUnsaved} /> : null}
    </DetailDialog>
  );
}
