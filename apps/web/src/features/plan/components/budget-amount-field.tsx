import type { Category } from "@trace/shared/categories";
import { CircleAlert } from "lucide-react";
import { CategoryToken } from "@/components/brand/category-token";
import { Input } from "@/components/ui/input";

/** The monthly limit, beside the picked category's token; focused when the form opens. */
export function BudgetAmountField({ category, value, error, onChange }: { category: Category | undefined; value: string; error?: string; onChange: (text: string) => void }) {
  return (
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
          value={value}
          aria-invalid={error ? true : undefined}
          aria-describedby={error ? "budget-amount-error" : undefined}
          onChange={(e) => onChange(e.target.value.replace(/[^\d.]/g, ""))}
          className="tabular h-14 text-title2"
        />
      </div>
      {error ? (
        <p id="budget-amount-error" role="alert" className="flex items-center gap-1.5 text-footnote text-expense">
          <CircleAlert className="size-4 shrink-0" aria-hidden="true" />
          {error}
        </p>
      ) : null}
    </div>
  );
}
