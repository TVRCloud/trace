import { useQuery } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import { pickable } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { formatMoney, parseAmount } from "@trace/shared/money";
import { type RecurringSeries, RECURRING_UNITS, UNIT_LABELS } from "@trace/shared/recurring";
import { ArrowLeftRight, Pause, Play, Trash2 } from "lucide-react";
import { useRef, useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { Spinner } from "@/components/ui/spinner";
import { useRecurringActions } from "@/hooks/use-recurring-actions";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { RecurringError } from "@/lib/recurring";
import { cn } from "@/lib/utils";
import { type RecurringFormErrors, type RecurringFormValues, emptyRecurringForm, recurringErrors, recurringFormFrom, toCreateRecurring, toUpdateRecurring } from "../utils/recurring-form";
import { RecurringAccountSelect } from "./recurring-account-select";
import { RecurringAutoSwitch } from "./recurring-auto-switch";
import { RecurringCategoryPicker } from "./recurring-category-picker";
import { RecurringKindSwitch } from "./recurring-kind-switch";

const AMOUNT_TEXT = /^\d{0,9}(\.\d{0,2})?$/;

export type RecurringDialogState = { mode: "create" } | { mode: "edit"; series: RecurringSeries } | null;

export const recurringHeading = (state: NonNullable<RecurringDialogState>) => (state.mode === "create" ? "New bill or repeat" : "Edit");

/** Create and edit one series: what it is, how often, from when, and whether Trace adds it by itself. */
export function RecurringForm({ series, onDone, onDirtyChange }: { series?: RecurringSeries; onDone: () => void; onDirtyChange?: (dirty: boolean) => void }) {
  const accounts = useQuery(accountsQuery);
  const categories = useQuery(categoriesQuery);
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const fallback = live[0]?.id ?? "";
  const [values, setValues] = useState<RecurringFormValues>(() => (series ? recurringFormFrom(series) : emptyRecurringForm(fallback)));
  const [initial] = useState(values);
  const [errors, setErrors] = useState<RecurringFormErrors>({});
  const [confirmDelete, setConfirmDelete] = useState(false);
  const id = useRef(newId());
  const { create, update, remove } = useRecurringActions();
  useReportDirty(JSON.stringify(values) !== JSON.stringify(initial) && !update.isSuccess, onDirtyChange);
  const pending = create.isPending || update.isPending;
  const accountId = values.accountId || fallback;

  const set = <K extends keyof RecurringFormValues>(key: K, value: RecurringFormValues[K]) => {
    setValues((v) => ({ ...v, [key]: value, ...(key === "type" ? { categoryId: "" } : {}) }));
    setErrors((e) => ({ ...e, [key]: undefined, form: undefined }));
  };

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    const filled = { ...values, accountId };
    try {
      if (series) {
        const parsed = toUpdateRecurring(filled, series);
        if (!parsed.ok) return setErrors(parsed.errors);
        if (parsed.input) await update.mutateAsync({ id: series.id, input: parsed.input });
      } else {
        const parsed = toCreateRecurring(filled, id.current);
        if (!parsed.ok) return setErrors(parsed.errors);
        await create.mutateAsync(parsed.input);
        id.current = newId();
      }
      onDone();
    } catch (err) {
      if (err instanceof RecurringError && err.issues.length) return setErrors(recurringErrors(err.issues));
      setErrors({ form: err instanceof Error ? err.message : "Couldn't save. Try again." });
    }
  }

  if (accounts.isSuccess && live.length === 0 && !series) {
    return <InlineMessage message="Add an account first: every bill comes out of one." />;
  }

  const amount = parseAmount(values.amount) ?? 0;
  const tone = values.type === "expense" ? "text-expense" : values.type === "income" ? "text-income" : "text-ink";
  const kindCategories = values.type === "transfer" ? [] : pickable(categories.data ?? [], values.type);
  const every = Number(values.every);

  return (
    <form onSubmit={submit} noValidate className="flex flex-col gap-5">
      <RecurringKindSwitch value={values.type} onChange={(t) => set("type", t)} />

      <div className="rounded-lg bg-card2 p-4">
        <label htmlFor="rc-amount" className="sr-only">
          Amount
        </label>
        <Input
          id="rc-amount"
          inputMode="decimal"
          autoComplete="off"
          autoFocus={!series}
          placeholder={formatMoney(0, { whole: true })}
          value={values.amount}
          aria-invalid={!!errors.amount}
          aria-describedby={errors.amount ? "rc-amount-error" : undefined}
          onChange={(e) => {
            const text = e.target.value.replace(/[^\d.]/g, "");
            if (AMOUNT_TEXT.test(text)) set("amount", text);
          }}
          className={cn("tabular h-auto w-full border-0 bg-transparent p-0 text-center font-display text-figure focus-visible:ring-0", tone)}
        />
        <p className="text-center text-footnote text-ink2" aria-live="polite">
          {amount ? formatMoney(amount) : " "}
        </p>
        {errors.amount ? <p id="rc-amount-error" role="alert" className="text-center text-footnote text-expense">{errors.amount}</p> : null}
        <label htmlFor="rc-payee" className="sr-only">
          What is it for?
        </label>
        <Input
          id="rc-payee"
          placeholder={values.type === "transfer" ? "Note (optional)" : "What is it for? (Rent, Netflix)"}
          maxLength={100}
          value={values.payee}
          onChange={(e) => set("payee", e.target.value)}
          className="mt-3 bg-card"
        />
        {errors.payee ? <p role="alert" className="mt-1 text-footnote text-expense">{errors.payee}</p> : null}
      </div>

      {values.type === "transfer" ? (
        <div className="grid grid-cols-1 items-end gap-2 sm:grid-cols-[1fr_auto_1fr]">
          <RecurringAccountSelect id="rc-from" label="From" accounts={live} value={accountId} onChange={(v) => set("accountId", v)} error={errors.accountId} />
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
          <RecurringAccountSelect id="rc-to" label="To" accounts={live.filter((a) => a.id !== accountId)} value={values.toAccountId} onChange={(v) => set("toAccountId", v)} error={errors.toAccountId} />
        </div>
      ) : (
        <>
          <RecurringAccountSelect id="rc-account" label="Account" accounts={live} value={accountId} onChange={(v) => set("accountId", v)} error={errors.accountId} />
          <RecurringCategoryPicker categories={kindCategories} value={values.categoryId} onChange={(v) => set("categoryId", v)} error={errors.categoryId} />
        </>
      )}

      <fieldset className="flex flex-col gap-2">
        <legend className="mb-1 text-subhead">Repeats every</legend>
        <div className="grid grid-cols-[minmax(0,5rem)_minmax(0,1fr)] gap-2">
          <Input
            id="rc-every"
            aria-label="Number"
            inputMode="numeric"
            autoComplete="off"
            value={values.every}
            aria-invalid={!!errors.every}
            onChange={(e) => {
              const text = e.target.value.replace(/\D/g, "").slice(0, 3);
              set("every", text);
            }}
            className="text-center"
          />
          <NativeSelect aria-label="Unit" value={values.unit} onChange={(e) => set("unit", e.target.value as RecurringFormValues["unit"])}>
            {RECURRING_UNITS.map((u) => (
              <option key={u} value={u}>
                {every === 1 ? UNIT_LABELS[u].one : UNIT_LABELS[u].many}
              </option>
            ))}
          </NativeSelect>
        </div>
        {errors.every ? <p role="alert" className="text-footnote text-expense">{errors.every}</p> : null}
        <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
          <div>
            <label htmlFor="rc-start" className="text-footnote text-ink2">
              Starts
            </label>
            <Input id="rc-start" type="date" value={values.startDate} onChange={(e) => set("startDate", e.target.value)} aria-invalid={!!errors.startDate} />
            {errors.startDate ? <p role="alert" className="mt-1 text-footnote text-expense">{errors.startDate}</p> : null}
          </div>
          <div>
            <label htmlFor="rc-end" className="text-footnote text-ink2">
              Ends (optional)
            </label>
            <Input id="rc-end" type="date" min={values.startDate || localDate()} value={values.endDate} onChange={(e) => set("endDate", e.target.value)} aria-invalid={!!errors.endDate} />
            {errors.endDate ? <p role="alert" className="mt-1 text-footnote text-expense">{errors.endDate}</p> : null}
          </div>
        </div>
      </fieldset>

      <RecurringAutoSwitch checked={values.autoPost} onChange={(on) => set("autoPost", on)} />

      <InlineMessage warn message={errors.form} />
      <Button type="submit" size="lg" disabled={pending}>
        {pending ? <Spinner /> : null}
        {series ? "Save changes" : "Add it"}
      </Button>

      {series ? (
        <div className="flex flex-col gap-2 border-t border-line2 pt-4 sm:flex-row">
          {series.nextDue !== null ? (
            <Button
              type="button"
              variant="secondary"
              disabled={update.isPending}
              onClick={() => update.mutate({ id: series.id, input: { paused: !series.paused } }, { onSuccess: onDone })}
            >
              {series.paused ? <Play /> : <Pause />} {series.paused ? "Resume" : "Pause"}
            </Button>
          ) : null}
          {confirmDelete ? (
            <div className="flex flex-1 items-center gap-2" role="group" aria-label="Confirm delete">
              <span className="flex-1 text-body-sm">Delete this? Past entries stay.</span>
              <Button type="button" variant="ghost" onClick={() => setConfirmDelete(false)}>
                Keep
              </Button>
              <Button
                type="button"
                variant="ghost"
                className="text-expense"
                disabled={remove.isPending}
                onClick={() => remove.mutate(series, { onSuccess: onDone })}
              >
                <Trash2 /> Delete
              </Button>
            </div>
          ) : (
            <Button type="button" variant="ghost" className="text-expense" onClick={() => setConfirmDelete(true)}>
              <Trash2 /> Delete
            </Button>
          )}
        </div>
      ) : null}
    </form>
  );
}
