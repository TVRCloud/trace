import { useQuery } from "@tanstack/react-query";
import { pickable } from "@trace/shared/categories";
import { formatMoney, parseAmount } from "@trace/shared/money";
import { type TransactionFormErrors, type TransactionFormValues, emptyTransactionForm, transactionFormFrom } from "@trace/shared/transaction-form";
import type { Transaction } from "@trace/shared/transactions";
import { ArrowLeftRight, Trash2 } from "lucide-react";
import { useRef, useState } from "react";
import { FirstAccountStep } from "@/components/accounts/first-account-step";
import { DraftNotice } from "@/components/feedback/draft-notice";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PendingHint } from "@/components/feedback/pending-hint";
import { SaveProblem } from "@/components/feedback/save-problem";
import { KindSwitch } from "@/components/pickers/kind-switch";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { useCanWrite } from "@/hooks/use-can-write";
import { useFocusFirstError } from "@/hooks/use-focus-first-error";
import { useFormDraft } from "@/hooks/use-form-draft";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { useToday } from "@/hooks/use-today";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { readDraft } from "@/lib/drafts";
import { useLastAccount } from "@/hooks/use-last-account";
import { useTransactionSave } from "@/hooks/use-transaction-save";
import { type EntryPreset, defaultFromAccount, presetEntry } from "../utils/entry-preset";
import { AmountField } from "./amount-field";
import { CategoryGrid } from "./category-grid";
import { TransactionAccountSelect } from "./transaction-account-select";

const ACTION = { expense: "Add expense", income: "Add income", transfer: "Move money" } as const;

/**
 * New entry and edit (old add-transaction sheet, laid out for the browser):
 * Spent / Received / Moved, a big amount, account and date, what it was for,
 * then the category grid or the From/To pair for a transfer.
 * Survives a weak connection (issue #56): a draft while typing, "still saving"
 * after 3 s, and when the save can't land, "Save when connection is back".
 * `initialValues` and `outboxKey` reopen a queued save that failed ("tap to fix"). `preset` opens a new entry
 * for something a screen knows (a transfer out of an account, a card's bill); it starts fresh, not from a draft.
 * `onDeleted` runs after Delete (the detail closes); without it, `onDone`.
 */
export function TransactionForm({
  transaction,
  onDone,
  onDirtyChange,
  initialValues,
  outboxKey,
  createId,
  preset,
  onDeleted,
}: {
  transaction?: Transaction;
  onDone: () => void;
  onDirtyChange?: (dirty: boolean) => void;
  initialValues?: TransactionFormValues;
  outboxKey?: string;
  createId?: string;
  preset?: EntryPreset;
  onDeleted?: () => void;
}) {
  const accounts = useQuery(accountsQuery);
  const categories = useQuery(categoriesQuery);
  const last = useLastAccount();
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const fallback = defaultFromAccount(live, last.read(), preset?.toAccountId);
  const today = useToday();
  const draftKey = `transaction.${transaction?.id ?? outboxKey ?? "new"}`;
  // What the form shows untouched: the row, or a blank entry (its defaults do not count as edits).
  const [baseline, setBaseline] = useState<TransactionFormValues>(() => (transaction ? transactionFormFrom(transaction) : preset ? presetEntry(preset, fallback, today) : emptyTransactionForm(fallback, today)));
  const [restored, setRestored] = useState(() => (initialValues || preset ? null : readDraft<TransactionFormValues>(draftKey)));
  const [values, setValues] = useState<TransactionFormValues>(() => initialValues ?? restored ?? baseline);
  const [errors, setErrors] = useState<TransactionFormErrors>({});
  const [attempt, setAttempt] = useState(0);
  const formRef = useRef<HTMLFormElement>(null);
  useFocusFirstError(formRef, attempt);
  const tx = useTransactionSave({ transaction, outboxKey, createId, onSaved: onDone });
  const dirty = JSON.stringify(values) !== JSON.stringify(baseline) && !tx.saved;
  const { discardDraft } = useFormDraft(draftKey, values, dirty);
  useReportDirty(dirty, onDirtyChange);
  const accountId = values.accountId || fallback;
  const { canWrite, reason } = useCanWrite("delete it");

  const set = <K extends keyof TransactionFormValues>(key: K, value: TransactionFormValues[K]) => {
    setValues((v) => ({ ...v, [key]: value, ...(key === "type" ? { categoryId: "" } : {}) }));
    setErrors((e) => ({ ...e, [key]: undefined, form: undefined }));
  };

  async function submit(e?: React.FormEvent, base?: number) {
    e?.preventDefault();
    if (tx.pending) return;
    const found = await tx.save({ ...values, accountId }, base);
    if (found) {
      setErrors(found);
      setAttempt((n) => n + 1);
    } else if (!transaction) last.write(accountId);
  }

  // With no account yet the person adds one here, then the form carries on with it (the preset stays).
  if (accounts.isSuccess && live.length === 0 && !transaction) {
    return <FirstAccountStep then="payment" accounts={accounts.data} onDirtyChange={onDirtyChange} />;
  }

  const amount = parseAmount(values.amount) ?? 0;
  const kindCategories = values.type === "transfer" ? [] : pickable(categories.data ?? [], values.type);
  const categoryName = categories.data?.find((c) => c.id === values.categoryId)?.name;
  const label = `${formatMoney(amount)} · ${values.payee || (values.type === "transfer" ? "Moved" : (categoryName ?? "Other"))}`;
  const latest = tx.latest;

  return (
    <form ref={formRef} onSubmit={submit} noValidate className="flex flex-col gap-5">
      {restored ? (
        <DraftNotice
          onStartOver={() => {
            discardDraft();
            setRestored(null);
            setValues(baseline);
            setErrors({});
          }}
        />
      ) : null}
      <KindSwitch value={values.type} onChange={(t) => set("type", t)} />

      <div className="rounded-lg bg-card2 p-4">
        <AmountField type={values.type} value={values.amount} onChange={(v) => set("amount", v)} error={errors.amount} autoFocus={!transaction} />
        <div className="mt-3 grid grid-cols-[repeat(auto-fit,minmax(min(100%,15rem),1fr))] gap-3">
          {values.type === "transfer" ? null : (
            <TransactionAccountSelect label="Account" className="bg-card" accounts={accounts.data ?? []} value={accountId} onChange={(v) => set("accountId", v)} error={errors.accountId} />
          )}
          <div>
            <label htmlFor="tx-date" className="text-footnote text-ink2">
              Date
            </label>
            <Input
              id="tx-date"
              type="date"
              max={today}
              value={values.date}
              onChange={(e) => set("date", e.target.value)}
              aria-invalid={!!errors.date}
              aria-describedby={errors.date ? "tx-date-error" : undefined}
              className="h-14 bg-card"
            />
            {errors.date ? <p id="tx-date-error" role="alert" className="mt-1 text-footnote text-expense">{errors.date}</p> : null}
          </div>
        </div>
        <label htmlFor="tx-payee" className="sr-only">
          What was it for?
        </label>
        <Input
          id="tx-payee"
          placeholder={values.type === "transfer" ? "Note (optional)" : "What was it for?"}
          maxLength={100}
          value={values.payee}
          onChange={(e) => set("payee", e.target.value)}
          aria-invalid={!!errors.payee}
          aria-describedby={errors.payee ? "tx-payee-error" : undefined}
          className="mt-3 bg-card"
        />
        {errors.payee ? <p id="tx-payee-error" role="alert" className="mt-1 text-footnote text-expense">{errors.payee}</p> : null}
      </div>

      {values.type === "transfer" ? (
        <div className="@container">
          <div className="grid grid-cols-[minmax(0,1fr)] items-end gap-2 @md:grid-cols-[minmax(0,1fr)_auto_minmax(0,1fr)]">
            <TransactionAccountSelect label="From" accounts={accounts.data ?? []} value={accountId} onChange={(v) => set("accountId", v)} error={errors.accountId} />
            <Button
              type="button"
              variant="secondary"
              size="icon"
              aria-label="Swap accounts"
              onClick={() => setValues((v) => ({ ...v, accountId: v.toAccountId, toAccountId: accountId }))}
              className="mx-auto"
            >
              <ArrowLeftRight />
            </Button>
            <TransactionAccountSelect label="To" accounts={accounts.data ?? []} exclude={accountId} value={values.toAccountId} onChange={(v) => set("toAccountId", v)} error={errors.toAccountId} />
          </div>
        </div>
      ) : (
        <CategoryGrid categories={kindCategories} value={values.categoryId} onChange={(v) => set("categoryId", v)} error={errors.categoryId} status={categories} />
      )}

      <InlineMessage warn message={errors.form} />
      <SaveProblem
        error={tx.error}
        action="save the transaction"
        onQueue={() => tx.queue(label, values)}
        onRetry={() => void submit()}
        latest={latest ? <p>Now {formatMoney(latest.amount)}{latest.payee ? ` · ${latest.payee}` : ""}. Use it, or save yours over it.</p> : undefined}
        onUseLatest={() => {
          if (!latest) return onDone();
          const next = transactionFormFrom(latest);
          setBaseline(next);
          setValues(next);
          tx.rebase(latest.updatedAt);
          tx.clearError();
        }}
        onKeepMine={() => {
          if (latest) tx.rebase(latest.updatedAt);
          void submit(undefined, latest?.updatedAt);
        }}
      />
      <div className="flex flex-col-reverse gap-2 sm:flex-row">
        {transaction ? (
          <Button
            type="button"
            variant="ghost"
            className="text-expense"
            // Deletes are never queued (states.md section 4): offline, the button says why it waits.
            disabled={!canWrite}
            title={reason}
            onClick={() => {
              tx.remove.mutate(transaction);
              (onDeleted ?? onDone)();
            }}
          >
            <Trash2 /> Delete
          </Button>
        ) : null}
        <Button type="submit" size="lg" className="sm:flex-1" disabled={tx.pending}>
          {tx.pending ? <Spinner /> : null}
          {transaction ? "Save changes" : ACTION[values.type]}
        </Button>
      </div>
      <PendingHint pending={tx.pending} />
    </form>
  );
}
