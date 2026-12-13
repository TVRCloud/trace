import { useQuery } from "@tanstack/react-query";
import type { ReviewItem } from "@trace/shared/captures";
import { type Category, pickable } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import { dayLabel } from "@trace/shared/transactions";
import { Check, X } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";
import { CategoryToken } from "@/components/brand/category-token";
import { Button } from "@/components/ui/button";
import { NativeSelect } from "@/components/ui/native-select";
import { useToday } from "@/hooks/use-today";
import { useTransactionActions } from "@/hooks/use-transaction-actions";
import { accountsQuery } from "@/lib/accounts";
import { describeError } from "@/lib/api-error";
import { updateTransaction } from "@/lib/transactions";
import { useReviewActions } from "../hooks/use-review-actions";
import { SourceLine } from "./source-line";

/** One payment to confirm. `bare`: shown inside the side panel, which is the card, so no card of its own. */
export function NeedsReviewRow({ item: t, categories, bare = false }: { item: ReviewItem; categories: Category[]; bare?: boolean }) {
  const today = useToday();
  const accounts = new Map((useQuery(accountsQuery).data ?? []).map((a) => [a.id, a]));
  const [categoryId, setCategoryId] = useState(t.categoryId ?? "");
  const [remember, setRemember] = useState(false);
  const [refiling, setRefiling] = useState(false);
  const { confirm } = useReviewActions();
  const { remove } = useTransactionActions();
  const category = categories.find((c) => c.id === categoryId);
  const kind = t.type === "income" ? "income" : "expense";

  const busy = confirm.isPending || refiling || remove.isPending;

  /** Re-files the payment when its category changed, then confirms it. A failure says so and leaves the row as it was. */
  const save = async () => {
    if (t.type !== "transfer" && categoryId && categoryId !== t.categoryId) {
      setRefiling(true);
      try {
        await updateTransaction(t.id, { categoryId });
      } catch (error) {
        toast.error(describeError(error, "change the category"));
        return;
      } finally {
        setRefiling(false);
      }
    }
    confirm.mutate({ id: t.id, remember });
  };

  const Root = bare ? "div" : "li";
  return (
    <Root className={bare ? "flex flex-col gap-3" : "flex flex-col gap-3 rounded-xl bg-card p-4 ring-1 ring-line2"}>
      <div className="flex items-center gap-3">
        <CategoryToken category={category} transfer={t.type === "transfer"} />
        <div className="min-w-0 flex-1">
          <p className="truncate text-headline">{t.payee || category?.name || "Payment"}</p>
          <p className="truncate text-footnote text-ink2">
            {t.type === "income" ? "Received" : "Paid"} · {accounts.get(t.accountId)?.name ?? "Account"} · {dayLabel(t.localDate, today)}
          </p>
          <SourceLine capture={t.capture} />
        </div>
        <p className={`tabular text-headline ${t.type === "income" ? "text-income" : ""}`}>
          {t.type === "income" ? "+" : "−"}
          {formatMoney(t.amount)}
        </p>
      </div>
      {t.type !== "transfer" ? (
        <div className="flex flex-wrap items-center gap-3">
          <NativeSelect aria-label="Category" variant="inline" value={categoryId} onChange={(e) => setCategoryId(e.target.value)}>
            {pickable(categories, kind).map((c) => (
              <option key={c.id} value={c.id}>
                {c.name}
              </option>
            ))}
          </NativeSelect>
          {t.payee ? (
            <label className="flex items-center gap-2 text-footnote text-ink2">
              <input type="checkbox" checked={remember} onChange={(e) => setRemember(e.target.checked)} className="accent-[var(--t-link)]" />
              Always do this for {t.payee}
            </label>
          ) : null}
        </div>
      ) : null}
      <div className="flex flex-wrap gap-2">
        <Button onClick={() => void save()} disabled={busy}>
          <Check /> Confirm
        </Button>
        <Button variant="ghost" onClick={() => remove.mutate(t)} disabled={busy}>
          <X /> Not mine
        </Button>
        <Button variant="ghost" onClick={() => remove.mutate(t)} disabled={busy}>
          Mark duplicate
        </Button>
      </div>
    </Root>
  );
}
