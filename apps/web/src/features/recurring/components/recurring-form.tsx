import { useQuery } from "@tanstack/react-query";
import { pickable } from "@trace/shared/categories";
import { formatMoney, parseAmount } from "@trace/shared/money";
import type { RecurringSeries } from "@trace/shared/recurring";
import { ArrowLeftRight } from "lucide-react";
import { useRef, useState } from "react";
import { FirstAccountStep } from "@/components/accounts/first-account-step";
import { DraftNotice } from "@/components/feedback/draft-notice";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PendingHint } from "@/components/feedback/pending-hint";
import { SaveProblem } from "@/components/feedback/save-problem";
import { Button } from "@/components/ui/button";
import { SwitchRow } from "@/components/ui/switch-row";
import { KindSwitch } from "@/components/pickers/kind-switch";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { useFocusFirstError } from "@/hooks/use-focus-first-error";
import { useFormDraft } from "@/hooks/use-form-draft";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { useToday } from "@/hooks/use-today";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { readDraft } from "@/lib/drafts";
import { cn } from "@/lib/utils";
import { useRecurringSave } from "../hooks/use-recurring-save";
import { type RecurringFormErrors, type RecurringFormValues, emptyRecurringForm, recurringFormFrom } from "../utils/recurring-form";
import { RecurringAccountSelect } from "./recurring-account-select";
import { RecurringCategoryPicker } from "./recurring-category-picker";
import { RecurringManage } from "./recurring-manage";
import { RecurringScheduleFields } from "./recurring-schedule-fields";

const AMOUNT_TEXT = /^\d{0,9}(\.\d{0,2})?$/;

export type RecurringDialogState = { mode: "create" } | { mode: "edit"; series: RecurringSeries } | null;

export const recurringHeading = (state: NonNullable<RecurringDialogState>) => (state.mode === "create" ? "New bill or repeat" : "Edit");

/**
 * Create and edit one series: what it is, how often, from when, and whether Trace adds it by itself.
 * Keeps a draft while typing and offers "Save when connection is back" when the save can't land (issue #56).
 */
export function RecurringForm({
  series,
  onDone,
  onDirtyChange,
  initialValues,
  outboxKey,
  createId,
}: {
  series?: RecurringSeries;
  onDone: () => void;
  onDirtyChange?: (dirty: boolean) => void;
  initialValues?: RecurringFormValues;
  outboxKey?: string;
  createId?: string;
}) {
  const accounts = useQuery(accountsQuery);
  const categories = useQuery(categoriesQuery);
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const fallback = live[0]?.id ?? "";
  const today = useToday();
  const draftKey = `recurring.${series?.id ?? outboxKey ?? "new"}`;
  const [baseline, setBaseline] = useState<RecurringFormValues>(() => (series ? recurringFormFrom(series) : emptyRecurringForm(fallback, today)));
  const [restored, setRestored] = useState(() => (initialValues ? null : readDraft<RecurringFormValues>(draftKey)));
  const [values, setValues] = useState<RecurringFormValues>(() => initialValues ?? restored ?? baseline);
  const [errors, setErrors] = useState<RecurringFormErrors>({});
  const [attempt, setAttempt] = useState(0);
  const formRef = useRef<HTMLFormElement>(null);
  useFocusFirstError(formRef, attempt);
  const rc = useRecurringSave({ series, outboxKey, createId, onSaved: onDone });
  const dirty = JSON.stringify(values) !== JSON.stringify(baseline) && !rc.saved;
  const { discardDraft } = useFormDraft(draftKey, values, dirty);
  useReportDirty(dirty, onDirtyChange);
  const accountId = values.accountId || fallback;

  const set = <K extends keyof RecurringFormValues>(key: K, value: RecurringFormValues[K]) => {
    setValues((v) => ({ ...v, [key]: value, ...(key === "type" ? { categoryId: "" } : {}) }));
    setErrors((e) => ({ ...e, [key]: undefined, form: undefined }));
  };

  async function submit(e?: React.FormEvent, base?: number) {
    e?.preventDefault();
    if (rc.pending) return;
    const found = await rc.save({ ...values, accountId }, base);
    if (found) {
      setErrors(found);
      setAttempt((n) => n + 1);
    }
  }

  // With no account yet the person adds one here, then the form carries on with it.
  if (accounts.isSuccess && live.length === 0 && !series) {
    return <FirstAccountStep then="bill" accounts={accounts.data} onDirtyChange={onDirtyChange} />;
  }

  const amount = parseAmount(values.amount) ?? 0;
  const tone = values.type === "expense" ? "text-expense" : values.type === "income" ? "text-income" : "text-ink";
  const kindCategories = values.type === "transfer" ? [] : pickable(categories.data ?? [], values.type);
  const label = `${formatMoney(amount)} · ${values.payee || "Repeat"}`;
  const latest = rc.latest;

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
          aria-invalid={!!errors.payee}
          aria-describedby={errors.payee ? "rc-payee-error" : undefined}
          className="mt-3 bg-card"
        />
        {errors.payee ? <p id="rc-payee-error" role="alert" className="mt-1 text-footnote text-expense">{errors.payee}</p> : null}
      </div>

      {values.type === "transfer" ? (
        <div className="@container">
          <div className="grid grid-cols-[minmax(0,1fr)] items-end gap-2 @md:grid-cols-[minmax(0,1fr)_auto_minmax(0,1fr)]">
            <RecurringAccountSelect id="rc-from" label="From" accounts={accounts.data ?? []} value={accountId} onChange={(v) => set("accountId", v)} error={errors.accountId} />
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
            <RecurringAccountSelect id="rc-to" label="To" accounts={accounts.data ?? []} exclude={accountId} value={values.toAccountId} onChange={(v) => set("toAccountId", v)} error={errors.toAccountId} />
          </div>
        </div>
      ) : (
        <>
          <RecurringAccountSelect id="rc-account" label="Account" accounts={accounts.data ?? []} value={accountId} onChange={(v) => set("accountId", v)} error={errors.accountId} />
          <RecurringCategoryPicker categories={kindCategories} value={values.categoryId} onChange={(v) => set("categoryId", v)} error={errors.categoryId} status={categories} />
        </>
      )}

      <RecurringScheduleFields values={values} errors={errors} set={set} />
      <div className="rounded-lg bg-card2 p-4">
        <SwitchRow
          label="Add it by itself when due"
          hint={values.autoPost ? "Trace adds it on the due date. You can still skip one." : "Off: it shows as due and waits for you to tap Add."}
          checked={values.autoPost}
          onChange={(on) => set("autoPost", on)}
        />
      </div>

      <InlineMessage warn message={errors.form} />
      <SaveProblem
        error={rc.error}
        action="save the bill"
        onQueue={() => rc.queue(label, values)}
        onRetry={() => void submit()}
        latest={latest ? <p>Now {formatMoney(latest.amount)}{latest.payee ? ` · ${latest.payee}` : ""}. Use it, or save yours over it.</p> : undefined}
        onUseLatest={() => {
          if (!latest) return onDone();
          const next = recurringFormFrom(latest);
          setBaseline(next);
          setValues(next);
          rc.rebase(latest.updatedAt);
          rc.clearError();
        }}
        onKeepMine={() => {
          if (latest) rc.rebase(latest.updatedAt);
          void submit(undefined, latest?.updatedAt);
        }}
      />
      <Button type="submit" size="lg" disabled={rc.pending}>
        {rc.pending ? <Spinner /> : null}
        {series ? "Save changes" : "Add it"}
      </Button>
      <PendingHint pending={rc.pending} />

      {series ? <RecurringManage series={series} onDone={onDone} /> : null}
    </form>
  );
}
