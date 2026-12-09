import { useQuery } from "@tanstack/react-query";
import { type Account, accountOwes, localDate } from "@trace/shared/accounts";
import { pickable } from "@trace/shared/categories";
import { formatMoney, parseAmount } from "@trace/shared/money";
import { newId } from "@trace/shared/id";
import {
  type TransactionFormErrors,
  type TransactionFormValues,
  emptyTransactionForm,
  toCreateTransaction,
  toUpdateTransaction,
  transactionErrors,
  transactionFormFrom,
} from "@trace/shared/transaction-form";
import type { Transaction } from "@trace/shared/transactions";
import { ArrowLeftRight, Trash2 } from "lucide-react";
import { useRef, useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { NativeSelect } from "@/components/ui/native-select";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { useTransactionActions } from "@/hooks/use-transaction-actions";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { TransactionError } from "@/lib/transactions";
import { cn } from "@/lib/utils";
import { useLastAccount } from "../hooks/use-last-account";
import { CategoryGrid } from "./category-grid";
import { KindSwitch } from "./kind-switch";

const AMOUNT_TEXT = /^\d{0,9}(\.\d{0,2})?$/;
const ACTION = { expense: "Add expense", income: "Add income", transfer: "Move money" } as const;

/**
 * New entry and edit (old add-transaction sheet, laid out for the browser):
 * Spent / Received / Moved, a big amount, account and date, what it was for,
 * then the category grid or the From/To pair for a transfer.
 */
export function TransactionForm({ transaction, onDone, onDirtyChange }: { transaction?: Transaction; onDone: () => void; onDirtyChange?: (dirty: boolean) => void }) {
  const accounts = useQuery(accountsQuery);
  const categories = useQuery(categoriesQuery);
  const last = useLastAccount();
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const fallback = live.find((a) => a.id === last.read())?.id ?? live[0]?.id ?? "";
  const [values, setValues] = useState<TransactionFormValues>(() => (transaction ? transactionFormFrom(transaction) : emptyTransactionForm(fallback)));
  // Edits are "unsaved" until saved or closed; a new entry only once something is typed (its defaults do not count).
  const [initial] = useState(values);
  const [errors, setErrors] = useState<TransactionFormErrors>({});
  const id = useRef(newId());
  const { create, update, remove } = useTransactionActions();
  useReportDirty(JSON.stringify(values) !== JSON.stringify(initial) && !update.isSuccess, onDirtyChange);
  const pending = create.isPending || update.isPending;
  const accountId = values.accountId || fallback;

  const set = <K extends keyof TransactionFormValues>(key: K, value: TransactionFormValues[K]) => {
    setValues((v) => ({ ...v, [key]: value, ...(key === "type" ? { categoryId: "" } : {}) }));
    setErrors((e) => ({ ...e, [key]: undefined, form: undefined }));
  };

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    const filled = { ...values, accountId };
    try {
      if (transaction) {
        const parsed = toUpdateTransaction(filled, transaction);
        if (!parsed.ok) return setErrors(parsed.errors);
        if (parsed.input) await update.mutateAsync({ id: transaction.id, input: parsed.input });
      } else {
        const parsed = toCreateTransaction(filled, id.current);
        if (!parsed.ok) return setErrors(parsed.errors);
        await create.mutateAsync(parsed.input);
        last.write(accountId);
        id.current = newId();
      }
      onDone();
    } catch (err) {
      if (err instanceof TransactionError && err.issues.length) return setErrors(transactionErrors(err.issues));
      setErrors({ form: err instanceof Error ? err.message : "Couldn't save. Try again." });
    }
  }

  if (accounts.isSuccess && live.length === 0 && !transaction) {
    return <InlineMessage message="Add an account first: every payment comes out of one." />;
  }

  const amount = parseAmount(values.amount) ?? 0;
  const tone = values.type === "expense" ? "text-expense" : values.type === "income" ? "text-income" : "text-ink";
  const sign = values.type === "expense" ? "−" : values.type === "income" ? "+" : "";
  const kindCategories = values.type === "transfer" ? [] : pickable(categories.data ?? [], values.type);

  return (
    <form onSubmit={submit} noValidate className="flex flex-col gap-5">
      <KindSwitch value={values.type} onChange={(t) => set("type", t)} />

      <div className="rounded-lg bg-card2 p-4">
        <label htmlFor="tx-amount" className="sr-only">
          Amount
        </label>
        <div className={cn("flex items-baseline justify-center gap-1 font-display", tone)}>
          <span className="text-title1" aria-hidden="true">{sign}</span>
          <Input
            id="tx-amount"
            inputMode="decimal"
            autoComplete="off"
            autoFocus={!transaction}
            placeholder={formatMoney(0, { whole: true })}
            value={values.amount}
            aria-invalid={!!errors.amount}
            aria-describedby={errors.amount ? "tx-amount-error" : undefined}
            onChange={(e) => {
              const text = e.target.value.replace(/[^\d.]/g, "");
              if (AMOUNT_TEXT.test(text)) set("amount", text);
            }}
            className={cn("tabular h-auto w-full max-w-[14ch] border-0 bg-transparent p-0 text-center font-display text-figure focus-visible:ring-0", tone)}
          />
        </div>
        <p className="text-center text-footnote text-ink2" aria-live="polite">
          {amount ? formatMoney(amount) : " "}
        </p>
        {errors.amount ? <p id="tx-amount-error" role="alert" className="text-center text-footnote text-expense">{errors.amount}</p> : null}
        <div className="mt-3 grid grid-cols-1 gap-2 sm:grid-cols-2">
          {values.type === "transfer" ? null : (
            <AccountSelect label="Account" accounts={live} value={accountId} onChange={(v) => set("accountId", v)} error={errors.accountId} />
          )}
          <div className={values.type === "transfer" ? "sm:col-span-2" : undefined}>
            <label htmlFor="tx-date" className="text-footnote text-ink2">
              Date
            </label>
            <Input id="tx-date" type="date" max={localDate()} value={values.date} onChange={(e) => set("date", e.target.value)} className="bg-card" />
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
          className="mt-3 bg-card"
        />
      </div>

      {values.type === "transfer" ? (
        <div className="grid grid-cols-1 items-end gap-2 sm:grid-cols-[1fr_auto_1fr]">
          <AccountSelect label="From" accounts={live} value={accountId} onChange={(v) => set("accountId", v)} error={errors.accountId} />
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
          <AccountSelect label="To" accounts={live.filter((a) => a.id !== accountId)} value={values.toAccountId} onChange={(v) => set("toAccountId", v)} error={errors.toAccountId} />
        </div>
      ) : (
        <CategoryGrid categories={kindCategories} value={values.categoryId} onChange={(v) => set("categoryId", v)} error={errors.categoryId} />
      )}

      <InlineMessage warn message={errors.form} />
      <div className="flex flex-col-reverse gap-2 sm:flex-row">
        {transaction ? (
          <Button
            type="button"
            variant="ghost"
            className="text-expense"
            onClick={() => {
              remove.mutate(transaction);
              onDone();
            }}
          >
            <Trash2 /> Delete
          </Button>
        ) : null}
        <Button type="submit" size="lg" className="flex-1" disabled={pending}>
          {pending ? <Spinner /> : null}
          {transaction ? "Save changes" : ACTION[values.type]}
        </Button>
      </div>
    </form>
  );
}

function AccountSelect({ label, accounts, value, onChange, error }: { label: string; accounts: Account[]; value: string; onChange: (id: string) => void; error?: string }) {
  const id = `tx-${label.toLowerCase()}`;
  return (
    <div>
      <label htmlFor={id} className="text-footnote text-ink2">
        {label}
      </label>
      <NativeSelect
        id={id}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        aria-invalid={!!error}
      >
        <option value="" disabled>
          Choose account
        </option>
        {accounts.map((a) => (
          <option key={a.id} value={a.id}>
            {a.name} · {formatMoney(accountOwes(a) ? -a.balance : a.balance, { whole: true })}
          </option>
        ))}
      </NativeSelect>
      {error ? <p role="alert" className="mt-1 text-footnote text-expense">{error}</p> : null}
    </div>
  );
}
