import { useQuery, useQueryClient } from "@tanstack/react-query";
import type { ReviewItem } from "@trace/shared/captures";
import { type Category, pickable } from "@trace/shared/categories";
import { signedAmount } from "@trace/shared/money-display";
import { dayLabel } from "@trace/shared/transactions";
import { Link } from "@tanstack/react-router";
import { Check, Pencil, X } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";
import { CategoryToken } from "@/components/brand/category-token";
import { ListRow } from "@/components/layout/list-row";
import { Button } from "@/components/ui/button";
import { NativeSelect } from "@/components/ui/native-select";
import { useToday } from "@/hooks/use-today";
import { useTransactionActions } from "@/hooks/use-transaction-actions";
import { accountsQuery } from "@/lib/accounts";
import { describeError } from "@/lib/api-error";
import { refreshMoney, updateTransaction } from "@/lib/transactions";
import { useReviewActions } from "../hooks/use-review-actions";
import { SourceLine } from "./source-line";

/** One payment to confirm, as a row of the Review list: its parsed details, then Confirm, Edit (opens it on Transactions), Not mine and Mark duplicate. */
export function NeedsReviewRow({ item: t, categories }: { item: ReviewItem; categories: Category[] }) {
  const today = useToday();
  const queryClient = useQueryClient();
  const accounts = new Map((useQuery(accountsQuery).data ?? []).map((a) => [a.id, a]));
  const [categoryId, setCategoryId] = useState(t.categoryId ?? "");
  const [remember, setRemember] = useState(false);
  const [refiling, setRefiling] = useState(false);
  const { confirm } = useReviewActions();
  const { remove } = useTransactionActions();
  const category = categories.find((c) => c.id === categoryId);
  const accountName = accounts.get(t.accountId)?.name ?? "Account";
  const kind = t.type === "income" ? "income" : "expense";

  const busy = confirm.isPending || refiling || remove.isPending;

  /** Re-files the payment when its category changed, then confirms it. A failure says so and leaves the row as it was. */
  const save = async () => {
    let refiled = false;
    if (t.type !== "transfer" && categoryId && categoryId !== t.categoryId) {
      setRefiling(true);
      try {
        await updateTransaction(t.id, { categoryId });
        refiled = true;
      } catch (error) {
        toast.error(describeError(error, "change the category"));
        return;
      } finally {
        setRefiling(false);
      }
    }
    // A successful confirm refreshes everything itself; if it fails after the refile, the row's category still changed, so refresh anyway.
    confirm.mutate({ id: t.id, remember }, { onError: () => (refiled ? void refreshMoney(queryClient) : undefined) });
  };

  return (
    <li className="flex flex-col gap-3 py-2">
      <ListRow
        as="static"
        leading={<CategoryToken category={category} transfer={t.type === "transfer"} className="size-10" />}
        title={t.payee || category?.name || "Payment"}
        subtitle={`${t.type === "income" ? "Received" : "Paid"} · ${accountName} · ${dayLabel(t.localDate, today)}`}
        cells={[category?.name ?? "", accountName, dayLabel(t.localDate, today)]}
        amount={{ text: signedAmount(t.type, t.amount), tone: t.type === "income" ? "income" : "ink" }}
      >
        <span className="block">
          <SourceLine capture={t.capture} />
        </span>
      </ListRow>
      <div className="flex flex-col gap-3 px-3 sm:pl-16.5">
        {t.type !== "transfer" ? (
          <div className="flex flex-wrap items-center gap-x-4 gap-y-2">
            <NativeSelect aria-label={`Category for ${t.payee || "this payment"}`} variant="inline" value={categoryId} onChange={(e) => setCategoryId(e.target.value)} className="h-10 min-w-36 bg-card2">
              {pickable(categories, kind).map((c) => (
                <option key={c.id} value={c.id}>
                  {c.name}
                </option>
              ))}
            </NativeSelect>
            {t.payee ? (
              <label className="flex items-center gap-2 text-footnote text-ink2">
                <input type="checkbox" checked={remember} onChange={(e) => setRemember(e.target.checked)} className="accent-primary" />
                Always do this for {t.payee}
              </label>
            ) : null}
          </div>
        ) : null}
        <div className="flex flex-wrap gap-2">
          <Button size="sm" onClick={() => void save()} disabled={busy}>
            <Check /> Confirm
          </Button>
          <Button size="sm" variant="secondary" asChild>
            <Link to="/transactions" search={{ open: t.id }}>
              <Pencil /> Edit
            </Link>
          </Button>
          <Button size="sm" variant="ghost" onClick={() => remove.mutate(t)} disabled={busy}>
            <X /> Not mine
          </Button>
          <Button size="sm" variant="ghost" onClick={() => remove.mutate(t)} disabled={busy}>
            Mark duplicate
          </Button>
        </div>
      </div>
    </li>
  );
}
