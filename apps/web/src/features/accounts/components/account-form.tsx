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
import { Spinner } from "@/components/ui/spinner";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { accountsQuery } from "@/lib/accounts";
import { AccountsApiError } from "../api/accounts-api";
import { useSaveAccount } from "../hooks/use-save-account";
import { AccountFormFields } from "./account-form-fields";
import { CardFace } from "./card-face";

export type DialogState = { mode: "create"; type: AccountType } | { mode: "edit"; account: Account } | null;

/** The title of the add or edit view for this state. */
export function accountTitle(state: NonNullable<DialogState>): string {
  if (state.mode === "create") return "New account";
  return state.account.archivedAt ? "Archived account" : "Edit account";
}

/**
 * Add or edit an account (old account sheet): live card preview, then the fields. It sits in a side panel on wide
 * windows and a dialog on narrow ones; `onDirtyChange` tells the frame whether closing needs to ask first.
 */
export function AccountForm({
  state,
  onClose,
  onArchive,
  onDelete,
  onDirtyChange,
}: {
  state: NonNullable<DialogState>;
  onClose: () => void;
  onArchive: (account: Account) => void;
  onDelete: (account: Account) => void;
  onDirtyChange?: (dirty: boolean) => void;
}) {
  // The form is built from the person's accounts (a shared limit is read off them): start it once they are loaded.
  const loaded = !useQuery(accountsQuery).isPending;
  return (
    <AccountFormBody
      key={`${state.mode === "edit" ? state.account.id : `new-${state.type}`}-${loaded}`}
      state={state}
      onClose={onClose}
      onArchive={onArchive}
      onDelete={onDelete}
      onDirtyChange={onDirtyChange}
    />
  );
}

function AccountFormBody({
  state,
  onClose,
  onArchive,
  onDelete,
  onDirtyChange,
}: {
  state: NonNullable<DialogState>;
  onClose: () => void;
  onArchive: (account: Account) => void;
  onDelete: (account: Account) => void;
  onDirtyChange?: (dirty: boolean) => void;
}) {
  const account = state.mode === "edit" ? state.account : null;
  const all = useQuery(accountsQuery).data ?? [];
  // Taken once: the accounts can change under an open form (another is archived), which must not look like an edit.
  const [initial] = useState(() => (account ? accountFormFrom(account, all) : emptyAccountForm(state.mode === "create" ? state.type : "bank")));
  const [values, setValues] = useState<AccountFormValues>(initial);
  const [errors, setErrors] = useState<FormErrors>({});
  const [formError, setFormError] = useState<string>();
  const save = useSaveAccount();
  const dirty = JSON.stringify(values) !== JSON.stringify(initial);

  const set = <K extends keyof AccountFormValues>(key: K, value: AccountFormValues[K]) => {
    setValues((v) => ({ ...v, [key]: value }));
    setErrors((e) => ({ ...e, [key]: undefined }));
  };

  // Tell the frame while there are unsaved edits; a saved form is not "unsaved" while it closes.
  useReportDirty(dirty && !save.isSuccess, onDirtyChange);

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

  return (
    <form onSubmit={submit} noValidate className="flex flex-col gap-6">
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
    </form>
  );
}
