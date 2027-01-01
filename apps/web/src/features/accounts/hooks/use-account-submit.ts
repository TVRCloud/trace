import { useQueryClient } from "@tanstack/react-query";
import { type FormErrors, fieldForIssue, toCreateInput, toUpdateInput } from "@trace/shared/account-form";
import type { Account, CreateAccountInput, UpdateAccountInput } from "@trace/shared/accounts";
import { useRef, useState } from "react";
import { toast } from "sonner";
import { useSaveAccount } from "@/hooks/use-save-account";
import { accountsQuery } from "@/lib/accounts";
import { ApiError, conflictCurrent, isStaleConflict } from "@/lib/api-error";
import { QUEUED_MESSAGE, enqueue, removeEntry } from "@/lib/outbox";
import { type AccountFormState, formStateFrom, shareLimitError, toFormValues } from "../utils/bank-fields";
import { savingsInput } from "../utils/counts-as-savings";

type Options = {
  /** The account being edited, null for a new one. */
  account: Account | null;
  all: Account[];
  values: AccountFormState;
  setValues: (values: AccountFormState) => void;
  /** Reopened from the pending list: the queued create's id and entry key. */
  createId?: string;
  outboxKey?: string;
  onClose: () => void;
};

/**
 * The account form's save (issue #56): field errors at their fields, a lost
 * connection offers "Save when connection is back", and a 409 CONFLICT offers
 * the latest values or keeping yours. Edits send the updatedAt they started
 * from, so a change made on another device is never overwritten unseen.
 */
export function useAccountSubmit({ account, all, values, setValues, createId, outboxKey, onClose }: Options) {
  const queryClient = useQueryClient();
  const save = useSaveAccount();
  const [errors, setErrors] = useState<FormErrors>({});
  /** Bumps on each submit that found field errors, so focus moves to the first one. */
  const [attempt, setAttempt] = useState(0);
  const [saveError, setSaveError] = useState<unknown>(null);
  // After a conflict the newest row becomes the base: the next save diffs against it.
  const [current, setCurrent] = useState<Account | null>(account);
  const last = useRef<{ kind: "create"; input: CreateAccountInput } | { kind: "update"; input: UpdateAccountInput; base: number } | null>(null);

  function showErrors(next: FormErrors) {
    setErrors(next);
    setAttempt((n) => n + 1);
  }

  function done() {
    if (outboxKey) removeEntry(outboxKey);
    onClose();
  }

  async function submit(target = current) {
    setSaveError(null);
    // A yes to "shares its limit" needs a card to share with (the API would take it as a limit of its own).
    const shareError = shareLimitError(values, all, account?.id ?? null);
    if (shareError) return showErrors({ shareLimitWith: shareError });
    try {
      if (target) {
        const parsed = toUpdateInput(toFormValues(values), target, all);
        if (!parsed.ok) return showErrors(parsed.errors);
        const savings = savingsInput(values.countsAsSavings, target.type, target);
        const input = parsed.input || savings ? { ...parsed.input, ...savings } : null;
        if (input) {
          last.current = { kind: "update", input, base: target.updatedAt };
          await save.mutateAsync({ kind: "update", account: target, input, base: target.updatedAt });
        }
      } else {
        const parsed = toCreateInput(toFormValues(values), createId ?? save.createId);
        if (!parsed.ok) return showErrors(parsed.errors);
        const input = { ...parsed.input, ...savingsInput(values.countsAsSavings, values.type, null) };
        last.current = { kind: "create", input };
        await save.mutateAsync({ kind: "create", input });
      }
      done();
    } catch (error) {
      if (error instanceof ApiError && error.issues.length) {
        const next: FormErrors = {};
        for (const issue of error.issues) {
          const field = fieldForIssue(issue.path);
          if (field) next[field] = issue.message;
        }
        if (Object.keys(next).length) return showErrors(next);
      }
      setSaveError(error);
    }
  }

  /** The newest row: from the 409 when the API sent it, else read again. */
  async function latestRow(): Promise<Account | null> {
    const fromError = conflictCurrent<Account>(saveError);
    if (fromError) return fromError;
    const list = await queryClient.fetchQuery({ ...accountsQuery, staleTime: 0 }).catch(() => null);
    return list?.find((a) => a.id === current?.id) ?? null;
  }

  return {
    save,
    errors,
    setErrors,
    attempt,
    saveError,
    submit: () => void submit(),
    queue: () => {
      const write = last.current;
      if (!write) return;
      enqueue({
        kind: write.kind === "create" ? "account.create" : "account.update",
        entityId: write.kind === "create" ? write.input.id : (current?.id ?? null),
        input: write.input,
        base: write.kind === "update" ? write.base : undefined,
        label: values.name.trim() || "New account",
        draft: values,
      });
      if (outboxKey) removeEntry(outboxKey);
      toast(QUEUED_MESSAGE);
      onClose();
    },
    conflict: isStaleConflict(saveError),
    takeLatest: async () => {
      const row = await latestRow();
      if (!row) return;
      setCurrent(row);
      setValues(formStateFrom(row, all));
      setSaveError(null);
    },
    keepMine: async () => {
      const row = await latestRow();
      if (!row) return;
      setCurrent(row);
      void submit(row);
    },
  };
}
