import { useQuery } from "@tanstack/react-query";
import { ALERT_MAX, ALERT_MIN, type Budget, createBudgetSchema } from "@trace/shared/budgets";
import { type Category, pickable } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { amountInputValue, parseAmount } from "@trace/shared/money";
import { monthName } from "@trace/shared/transactions";
import { useRef, useState } from "react";
import { CategoryToken } from "@/components/brand/category-token";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { categoriesQuery } from "@/lib/categories";
import { cn } from "@/lib/utils";
import { useBudgetActions } from "../hooks/use-budget-actions";

export type BudgetDialogState = { mode: "create"; month: string; taken: string[] } | { mode: "edit"; budget: Budget } | null;

/**
 * Add or edit a budget (old budget sheet): the category (hidden when it
 * already has one this month), the monthly limit, "Warn me at", carry over
 * what is left, and Active.
 */
export function BudgetDialog({ state, onClose }: { state: BudgetDialogState; onClose: () => void }) {
  return (
    <Dialog open={!!state} onOpenChange={(open) => (open ? null : onClose())}>
      {state ? <Body key={state.mode === "edit" ? state.budget.id : state.month} state={state} onClose={onClose} /> : null}
    </Dialog>
  );
}

function Body({ state, onClose }: { state: NonNullable<BudgetDialogState>; onClose: () => void }) {
  const editing = state.mode === "edit" ? state.budget : null;
  const month = editing?.month ?? (state.mode === "create" ? state.month : "");
  const categories = useQuery(categoriesQuery);
  const options = pickable(categories.data ?? [], "expense").filter((c) => editing || (state.mode === "create" && !state.taken.includes(c.id)));
  const [categoryId, setCategoryId] = useState(editing?.categoryId ?? "");
  const [amount, setAmount] = useState(editing ? amountInputValue(editing.amount) : "");
  const [alert, setAlert] = useState(editing?.alertPercent ?? 80);
  const [rollover, setRollover] = useState(editing?.rollover ?? false);
  const [active, setActive] = useState(editing?.active ?? true);
  const [error, setError] = useState<string>();
  const id = useRef(newId());
  const { create, update, remove } = useBudgetActions();
  const category: Category | undefined = (categories.data ?? []).find((c) => c.id === categoryId);
  const [y, m] = month.split("-").map(Number);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setError(undefined);
    const paise = parseAmount(amount);
    const input = { id: id.current, categoryId, month, amount: paise ?? 0, alertPercent: alert, rollover, active };
    const parsed = createBudgetSchema.safeParse(input);
    if (!parsed.success) return setError(parsed.error.issues[0]?.message);
    try {
      if (editing) await update.mutateAsync({ id: editing.id, input: { amount: input.amount, alertPercent: alert, rollover, active } });
      else await create.mutateAsync(input);
      onClose();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Couldn't save. Try again.");
    }
  }

  return (
    <DialogContent className="max-h-[92dvh] gap-0 overflow-y-auto p-0 sm:max-w-md">
      <form onSubmit={submit} noValidate>
        <DialogHeader className="px-6 pt-6">
          <DialogTitle className="text-title3">{editing ? `Edit ${category?.name ?? "budget"}` : "New budget"}</DialogTitle>
          <DialogDescription className="text-body-sm text-ink2">
            Monthly limit for {monthName(m ?? 1)} {y}
          </DialogDescription>
        </DialogHeader>
        <div className="flex flex-col gap-5 px-6 py-5">
          <div className="flex items-center gap-3">
            <CategoryToken category={category} className="size-12" />
            <label className="sr-only" htmlFor="budget-amount">
              Monthly limit
            </label>
            <Input id="budget-amount" inputMode="decimal" placeholder="5000" autoFocus value={amount} onChange={(e) => setAmount(e.target.value.replace(/[^\d.]/g, ""))} className="tabular h-14 font-display text-title2" />
          </div>
          {editing ? null : (
            <fieldset>
              <legend className="mb-2 text-subhead">Category</legend>
              <div role="radiogroup" aria-label="Category" className="grid grid-cols-[repeat(auto-fill,minmax(4.5rem,1fr))] gap-2">
                {options.map((c) => (
                  <button key={c.id} type="button" role="radio" aria-checked={c.id === categoryId} onClick={() => setCategoryId(c.id)} className="flex flex-col items-center gap-1.5 rounded-md p-1.5 text-caption outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
                    <CategoryToken category={c} className={cn("size-11", c.id === categoryId && "ring-2 ring-ink ring-offset-2 ring-offset-popover")} />
                    <span className={cn("w-full truncate text-center", c.id === categoryId ? "font-semibold" : "text-ink2")}>{c.name}</span>
                  </button>
                ))}
              </div>
            </fieldset>
          )}
          <div className="flex flex-col gap-3 rounded-lg bg-card2 p-4">
            <label htmlFor="budget-alert" className="text-subhead">
              Warn me at {alert}% of the limit
            </label>
            <input id="budget-alert" type="range" min={ALERT_MIN} max={ALERT_MAX} step={5} value={alert} onChange={(e) => setAlert(Number(e.target.value))} className="accent-[var(--t-link)]" />
            <Toggle label="Carry over what is left" hint="Last month's leftover adds to this month's limit" checked={rollover} onChange={setRollover} />
            <Toggle label="Active" hint="Off pauses alerts for this budget" checked={active} onChange={setActive} />
          </div>
          <InlineMessage warn message={error} />
        </div>
        <DialogFooter className="mx-0 mb-0 rounded-b-xl px-6">
          {editing ? (
            <Button
              type="button"
              variant="ghost"
              className="mr-auto text-expense"
              onClick={() => {
                remove.mutate(editing);
                onClose();
              }}
            >
              Delete
            </Button>
          ) : null}
          <Button type="button" variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button type="submit" disabled={create.isPending || update.isPending}>
            {create.isPending || update.isPending ? <Spinner /> : null} {editing ? "Save changes" : "Add budget"}
          </Button>
        </DialogFooter>
      </form>
    </DialogContent>
  );
}

function Toggle({ label, hint, checked, onChange }: { label: string; hint: string; checked: boolean; onChange: (v: boolean) => void }) {
  return (
    <label className="flex cursor-pointer items-center justify-between gap-3">
      <span>
        <span className="block text-body-sm">{label}</span>
        <span className="block text-caption text-ink2">{hint}</span>
      </span>
      <input type="checkbox" role="switch" checked={checked} onChange={(e) => onChange(e.target.checked)} className="size-5 accent-[var(--t-link)]" />
    </label>
  );
}
