import { useQuery } from "@tanstack/react-query";
import { ALERT_MAX, ALERT_MIN, type Budget } from "@trace/shared/budgets";
import { type Category, pickable } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { formatMoney, parseAmount } from "@trace/shared/money";
import { monthName } from "@trace/shared/transactions";
import { CircleAlert } from "lucide-react";
import { useRef, useState } from "react";
import { toast } from "sonner";
import { CategoryToken } from "@/components/brand/category-token";
import { DraftNotice } from "@/components/feedback/draft-notice";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PendingHint } from "@/components/feedback/pending-hint";
import { SaveProblem } from "@/components/feedback/save-problem";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { useCanWrite } from "@/hooks/use-can-write";
import { useFocusFirstError } from "@/hooks/use-focus-first-error";
import { useFormDraft } from "@/hooks/use-form-draft";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { ApiError, conflictCurrent } from "@/lib/api-error";
import { categoriesQuery } from "@/lib/categories";
import { readDraft } from "@/lib/drafts";
import { QUEUED_MESSAGE, enqueue, removeEntry } from "@/lib/outbox";
import { useBudgetActions } from "../hooks/use-budget-actions";
import { type BudgetFieldErrors, type BudgetFormValues, EMPTY_BUDGET_FORM, budgetFieldErrors, budgetFormFrom, toCreateBudget, toUpdateBudget } from "../utils/budget-form";
import { BudgetCategoryPicker } from "./budget-category-picker";
import { BudgetToggle } from "./budget-toggle";

export type BudgetDialogState =
  | {
      mode: "create";
      month: string;
      taken: string[];
      /** Reopened from a queued save that failed ("Couldn't save, tap to fix"): its key, id and values. */
      retry?: { key: string; id: string; values: BudgetFormValues };
    }
  | { mode: "edit"; budget: Budget }
  | null;

/** The title and note of the add or edit view for this state. */
export function budgetHeading(state: NonNullable<BudgetDialogState>, categoryName?: string) {
  const month = state.mode === "edit" ? state.budget.month : state.month;
  const [y, m] = month.split("-").map(Number);
  return { title: state.mode === "edit" ? `Edit ${categoryName ?? "budget"}` : "New budget", description: `Monthly limit for ${monthName(m ?? 1)} ${y}` };
}

/**
 * Add or edit a budget (old budget sheet): the category (hidden when it already has one this month), the monthly
 * limit, "Warn me at", carry over what is left, and Active. Shown in a side panel or a dialog by its page.
 */
export function BudgetForm({ state, onClose, onDirtyChange }: { state: NonNullable<BudgetDialogState>; onClose: () => void; onDirtyChange?: (dirty: boolean) => void }) {
  const key = state.mode === "edit" ? state.budget.id : (state.retry?.key ?? state.month);
  return <Body key={key} state={state} onClose={onClose} onDirtyChange={onDirtyChange} />;
}

function Body({ state, onClose, onDirtyChange }: { state: NonNullable<BudgetDialogState>; onClose: () => void; onDirtyChange?: (dirty: boolean) => void }) {
  const editing = state.mode === "edit" ? state.budget : null;
  const retry = state.mode === "create" ? state.retry : undefined;
  const month = editing?.month ?? (state.mode === "create" ? state.month : "");
  const draftKey = editing ? `budget.${editing.id}` : `budget.new.${month}`;
  const categories = useQuery(categoriesQuery);
  const options = pickable(categories.data ?? [], "expense").filter((c) => editing || (state.mode === "create" && !state.taken.includes(c.id)));
  const [initial] = useState<BudgetFormValues>(() => (editing ? budgetFormFrom(editing) : EMPTY_BUDGET_FORM));
  const [values, setValues] = useState<BudgetFormValues>(() => retry?.values ?? readDraft<BudgetFormValues>(draftKey) ?? initial);
  const [fields, setFields] = useState<BudgetFieldErrors>({});
  const [formMessage, setFormMessage] = useState<string>();
  const [saveError, setSaveError] = useState<unknown>(null);
  const [attempt, setAttempt] = useState(0);
  const dirty = JSON.stringify(values) !== JSON.stringify(initial);
  useReportDirty(dirty, onDirtyChange);
  const { restored, discardDraft } = useFormDraft(draftKey, values, dirty);
  const form = useRef<HTMLFormElement>(null);
  useFocusFirstError(form, attempt);
  const id = useRef(retry?.id ?? newId());
  // The version this edit started from; a 409 means someone saved a newer one (ADR 0032).
  const base = useRef(editing?.updatedAt);
  const { create, update, remove } = useBudgetActions();
  const { canWrite, reason } = useCanWrite("delete this budget");
  const pending = create.isPending || update.isPending;
  const category: Category | undefined = (categories.data ?? []).find((c) => c.id === values.categoryId);

  const set = <K extends keyof BudgetFormValues>(k: K, v: BudgetFormValues[K]) => {
    setValues((prev) => ({ ...prev, [k]: v }));
    if (k === "amount" || k === "categoryId") setFields((f) => ({ ...f, [k]: undefined }));
    setFormMessage(undefined);
  };

  const showProblems = (next: { fields: BudgetFieldErrors; form?: string }) => {
    setFields(next.fields);
    setFormMessage(next.form);
    setAttempt((n) => n + 1);
  };

  /** The request this form sends, or the problems to show. */
  function build() {
    if (editing) {
      if (parseAmount(values.amount) === null || (parseAmount(values.amount) ?? 0) <= 0) return { ok: false as const, fields: { amount: "Enter an amount greater than 0, like 5000." } };
      return { ok: true as const, kind: "budget.update" as const, input: toUpdateBudget(values) };
    }
    const parsed = toCreateBudget(values, id.current, month);
    return parsed.ok ? { ok: true as const, kind: "budget.create" as const, input: parsed.input } : parsed;
  }

  async function save() {
    setSaveError(null);
    setFormMessage(undefined);
    const built = build();
    if (!built.ok) return showProblems(built);
    try {
      if (editing) await update.mutateAsync({ id: editing.id, input: toUpdateBudget(values), base: base.current });
      else if (built.kind === "budget.create") await create.mutateAsync(built.input);
      if (retry) removeEntry(retry.key);
      discardDraft();
      onClose();
    } catch (err) {
      if (err instanceof ApiError && err.issues.length) return showProblems(budgetFieldErrors(err.issues));
      // A 409 without `current` is a duplicate (this category already has a budget this month), not an edit elsewhere.
      if (err instanceof ApiError && err.status === 409 && !conflictCurrent(err)) {
        return showProblems(editing ? { fields: {}, form: err.message } : { fields: { categoryId: err.message } });
      }
      setSaveError(err);
    }
  }

  function queue() {
    const built = build();
    if (!built.ok) return;
    enqueue({
      kind: built.kind,
      entityId: editing?.id ?? id.current,
      input: built.input,
      base: editing?.updatedAt,
      label: `${category?.name ?? "Budget"} · ${formatMoney(parseAmount(values.amount) ?? 0, { whole: true })}`,
      draft: values,
    });
    toast(QUEUED_MESSAGE);
    discardDraft();
    onClose();
  }

  const current = conflictCurrent<Budget>(saveError);

  return (
    <form
      ref={form}
      onSubmit={(e) => {
        e.preventDefault();
        void save();
      }}
      noValidate
      className="flex flex-col gap-5"
    >
      {restored && !retry ? (
        <DraftNotice
          onStartOver={() => {
            discardDraft();
            setValues(initial);
            setFields({});
          }}
        />
      ) : null}
      <div className="flex flex-col gap-1.5">
        <div className="flex items-center gap-3">
          <CategoryToken category={category} className="size-12" />
          <label className="sr-only" htmlFor="budget-amount">
            Monthly limit
          </label>
          <Input
            id="budget-amount"
            inputMode="decimal"
            placeholder="5000"
            autoFocus
            value={values.amount}
            aria-invalid={fields.amount ? true : undefined}
            aria-describedby={fields.amount ? "budget-amount-error" : undefined}
            onChange={(e) => set("amount", e.target.value.replace(/[^\d.]/g, ""))}
            className="tabular h-14 font-display text-title2"
          />
        </div>
        {fields.amount ? (
          <p id="budget-amount-error" role="alert" className="flex items-center gap-1.5 text-footnote text-expense">
            <CircleAlert className="size-4 shrink-0" aria-hidden="true" />
            {fields.amount}
          </p>
        ) : null}
      </div>
      {editing ? null : (
        <BudgetCategoryPicker
          options={options}
          value={values.categoryId}
          onChange={(v) => set("categoryId", v)}
          error={fields.categoryId}
          status={categories.isPending ? "pending" : categories.isError && !categories.data ? "error" : "success"}
          onRetry={() => void categories.refetch()}
        />
      )}
      <div className="flex flex-col gap-3 rounded-lg bg-card2 p-4">
        <label htmlFor="budget-alert" className="text-subhead">
          Warn me at {values.alert}% of the limit
        </label>
        <input id="budget-alert" type="range" min={ALERT_MIN} max={ALERT_MAX} step={5} value={values.alert} onChange={(e) => set("alert", Number(e.target.value))} className="accent-[var(--t-link)]" />
        <BudgetToggle label="Carry over what is left" hint="Last month's leftover adds to this month's limit" checked={values.rollover} onChange={(v) => set("rollover", v)} />
        <BudgetToggle label="Active" hint="Off pauses alerts for this budget" checked={values.active} onChange={(v) => set("active", v)} />
      </div>
      <InlineMessage warn message={formMessage} />
      <SaveProblem
        error={saveError}
        action="save the budget"
        onQueue={queue}
        onRetry={() => void save()}
        latest={current ? <p>It now says {formatMoney(current.amount, { whole: true })} a month, warn at {current.alertPercent}%.</p> : undefined}
        onUseLatest={
          current
            ? () => {
                base.current = current.updatedAt;
                setValues(budgetFormFrom(current));
                setSaveError(null);
              }
            : undefined
        }
        onKeepMine={
          current
            ? () => {
                base.current = current.updatedAt;
                void save();
              }
            : undefined
        }
      />
      <div className="flex flex-col gap-2">
        <div className="flex gap-2">
          {editing ? (
            <Button
              type="button"
              variant="ghost"
              className="text-expense"
              disabled={!canWrite}
              title={reason}
              onClick={() => {
                remove.mutate(editing);
                discardDraft();
                onClose();
              }}
            >
              Delete
            </Button>
          ) : null}
          <Button type="submit" size="lg" className="flex-1" disabled={pending}>
            {pending ? <Spinner /> : null} {editing ? "Save changes" : "Add budget"}
          </Button>
        </div>
        <PendingHint pending={pending} />
        {reason && editing ? <p className="text-footnote text-ink2">{reason}</p> : null}
      </div>
    </form>
  );
}
