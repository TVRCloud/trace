import type { Account } from "@trace/shared/accounts";
import type { UnsavedGate } from "@/hooks/use-unsaved-gate";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { AccountForm, type DialogState, accountTitle } from "./account-form";

export type { DialogState } from "./account-form";

/** Add or edit an account in a dialog (a bottom sheet on a phone); closing with unsaved edits asks first. */
export function AccountDialog({
  state,
  onClose,
  onArchive,
  onDelete,
  gate,
}: {
  state: DialogState;
  onClose: () => void;
  onArchive: (account: Account) => void;
  onDelete: (account: Account) => void;
  gate: UnsavedGate;
}) {
  return (
    <DetailDialog open={!!state} title={state ? accountTitle(state) : ""} description="Name the account, pick its type and colour, and add its balance." onClose={onClose} gate={gate}>
      {state ? <AccountForm state={state} onClose={onClose} onArchive={onArchive} onDelete={onDelete} onDirtyChange={gate.setUnsaved} /> : null}
    </DetailDialog>
  );
}
