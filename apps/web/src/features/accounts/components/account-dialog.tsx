import {
  type AccountFormValues,
  type FormErrors,
  accountFormFrom,
  emptyAccountForm,
  fieldForIssue,
  toCreateInput,
  toUpdateInput,
} from "@trace/shared/account-form";
import { type Account, type AccountType, shareableCards } from "@trace/shared/accounts";
import { parseAmount } from "@trace/shared/money";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Spinner } from "@/components/ui/spinner";
import { accountsQuery } from "@/lib/accounts";
import { AccountsApiError } from "../api/accounts-api";
import { useSaveAccount } from "../hooks/use-save-account";
import { AccountFormFields } from "./account-form-fields";
import { CardFace } from "./card-face";

export type DialogState = { mode: "create"; type: AccountType } | { mode: "edit"; account: Account } | null;

/**
 * Add or edit an account (old account sheet): live card preview, then the
 * fields. A dialog on wide windows, a bottom sheet on phones. Closing with
 * unsaved edits asks first.
 */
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
  // The form is built from the person's accounts (a shared limit is read off them): start it once they are loaded.
  const loaded = !useQuery(accountsQuery).isPending;
  return (
    <Dialog open={!!state} onOpenChange={(open) => (open ? null : onClose())}>
      {state ? (
        <AccountDialogBody
          key={`${state.mode === "edit" ? state.account.id : `new-${state.type}`}-${loaded}`}
          state={state}
          onClose={onClose}
          onArchive={onArchive}
          onDelete={onDelete}
        />
      ) : null}
    </Dialog>
  );
}

function AccountDialogBody({
  state,
  onClose,
  onArchive,
  onDelete,
}: {
  state: NonNullable<DialogState>;
  onClose: () => void;
  onArchive: (account: Account) => void;
  onDelete: (account: Account) => void;
}) {
  const account = state.mode === "edit" ? state.account : null;
  const all = useQuery(accountsQuery).data ?? [];
  const initial = account ? accountFormFrom(account, all) : emptyAccountForm(state.mode === "create" ? state.type : "bank");
  const [values, setValues] = useState<AccountFormValues>(initial);
  const [errors, setErrors] = useState<FormErrors>({});
  const [formError, setFormError] = useState<string>();
  const [confirmDiscard, setConfirmDiscard] = useState(false);
  const save = useSaveAccount();
  const dirty = JSON.stringify(values) !== JSON.stringify(initial);

  const set = <K extends keyof AccountFormValues>(key: K, value: AccountFormValues[K]) => {
    setValues((v) => ({ ...v, [key]: value }));
    setErrors((e) => ({ ...e, [key]: undefined }));
  };

  function close() {
    if (dirty && !save.isSuccess) setConfirmDiscard(true);
    else onClose();
  }

  function showErrors(next: FormErrors) {
    setErrors(next);
    const first = Object.keys(next)[0];
    if (first) document.querySelector<HTMLElement>(`[data-field="${first}"] input, [data-field="${first}"] button`)?.focus();
  }

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setFormError(undefined);
    try {
      if (account) {
        const parsed = toUpdateInput(values, account, all);
        if (!parsed.ok) return showErrors(parsed.errors);
        if (parsed.input) await save.mutateAsync({ kind: "update", account, input: parsed.input });
      } else {
        const parsed = toCreateInput(values, save.createId);
        if (!parsed.ok) return showErrors(parsed.errors);
        await save.mutateAsync({ kind: "create", input: parsed.input });
      }
      onClose();
    } catch (error) {
      if (error instanceof AccountsApiError && error.issues.length) {
        const next: FormErrors = {};
        for (const issue of error.issues) {
          const field = fieldForIssue(issue.path);
          if (field) next[field] = issue.message;
        }
        if (Object.keys(next).length) return showErrors(next);
      }
      setFormError(error instanceof Error ? error.message : "Couldn't save. Try again.");
    }
  }

  const preview = {
    name: values.name,
    type: values.type,
    color: values.color,
    card: values.type === "credit_card" ? { network: values.network, nameOnCard: values.nameOnCard || null, lastFour: values.lastFour || null, creditLimit: null, billDay: null, dueDay: null, creditLineId: "", billTogether: false } : null,
    matchDigits: values.matchDigits.split(/[\s,]+/).filter((d) => d.length === 4),
    balance: (() => {
      const typed = parseAmount(values.balance) ?? 0;
      return values.type === "credit_card" ? -typed : typed;
    })(),
  };
  const title = account ? (account.archivedAt ? "Archived account" : "Edit account") : "New account";

  return (
    <DialogContent
      showCloseButton={false}
      onEscapeKeyDown={(e) => {
        e.preventDefault();
        close();
      }}
      onPointerDownOutside={(e) => {
        e.preventDefault();
        close();
      }}
      className="max-h-[92dvh] gap-0 overflow-y-auto p-0 sm:max-w-lg max-sm:top-auto max-sm:bottom-0 max-sm:max-w-full max-sm:translate-y-0 max-sm:rounded-b-none"
    >
      <form onSubmit={submit} noValidate className="flex flex-col">
        <DialogHeader className="sticky top-0 z-10 flex-row items-center justify-between gap-2 bg-popover/90 px-5 py-3 backdrop-blur">
          <Button type="button" variant="ghost" size="sm" onClick={close}>
            Cancel
          </Button>
          <DialogTitle className="text-headline">{title}</DialogTitle>
          <span className="w-16" aria-hidden="true" />
        </DialogHeader>
        <DialogDescription className="sr-only">Name the account, pick its type and colour, and add its balance.</DialogDescription>

        <div className="flex flex-col gap-6 px-5 pb-5">
          <div className="mx-auto w-[min(100%,20rem)] py-2" style={{ filter: "drop-shadow(0 1.5rem 2.5rem rgb(0 0 0 / 0.3))" }}>
            <CardFace account={preview} />
          </div>
          <InlineMessage message={formError} warn />
          <AccountFormFields values={values} errors={errors} set={set} editing={!!account} shareable={shareableCards(all, account?.id ?? null)} />

          {account && !account.archivedAt ? (
            <div className="flex flex-col gap-2 border-t border-line2 pt-4">
              <Button type="button" variant="destructive" onClick={() => onArchive(account)}>
                Archive account
              </Button>
              {account.hasTransactions ? null : (
                <Button type="button" variant="ghost" className="text-expense" onClick={() => onDelete(account)}>
                  Delete account
                </Button>
              )}
            </div>
          ) : null}
        </div>

        <div className="sticky bottom-0 flex flex-col gap-2 border-t border-line2 bg-popover/95 px-5 py-4 backdrop-blur">
          {confirmDiscard ? (
            <>
              <p className="text-body-sm text-ink2">Your edits to this account will be lost.</p>
              <div className="flex gap-2">
                <Button type="button" variant="secondary" className="flex-1" onClick={() => setConfirmDiscard(false)}>
                  Keep editing
                </Button>
                <Button type="button" variant="destructive" className="flex-1" onClick={onClose}>
                  Discard
                </Button>
              </div>
            </>
          ) : (
            <Button type="submit" size="lg" className="w-full" disabled={save.isPending || (!!account && !dirty)}>
              {save.isPending ? (
                <>
                  <Spinner /> Saving…
                </>
              ) : account ? (
                "Save changes"
              ) : (
                "Create account"
              )}
            </Button>
          )}
        </div>
      </form>
    </DialogContent>
  );
}
