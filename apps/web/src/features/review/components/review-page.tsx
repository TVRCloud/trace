import { useQuery } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import { type Capture, REASON_TEXT, type ReviewItem } from "@trace/shared/captures";
import { type Category, pickable } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { formatMoney } from "@trace/shared/money";
import { dayLabel } from "@trace/shared/transactions";
import { Check, CheckCheck, MessageSquareText, Smartphone, Trash2, X } from "lucide-react";
import { useState } from "react";
import { CategoryToken } from "@/components/brand/category-token";
import { EmptyState } from "@/components/feedback/empty-state";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useTransactionActions } from "@/hooks/use-transaction-actions";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { reviewQuery } from "../api/review-api";
import { useReviewActions } from "../hooks/use-review-actions";

const selectClass = "h-10 rounded-md bg-card2 px-3 text-body-sm text-ink outline-none focus-visible:ring-3 focus-visible:ring-ring/40";

/**
 * Review (old reconcile): "Needs review" holds payments read from your bank
 * messages, to confirm, re-file, or remove as "Not mine" or a duplicate;
 * "Couldn't match" holds messages to turn into a payment or discard.
 */
export function ReviewPage() {
  const query = useQuery(reviewQuery);
  const [tab, setTab] = useState<"needs" | "match">("needs");
  const actions = useReviewActions();
  const needs = query.data?.needsReview ?? [];
  const match = query.data?.couldntMatch ?? [];
  const categories = useQuery(categoriesQuery).data ?? [];

  return (
    <>
      <PageHeader
        title="Review"
        subtitle="Payments read from your bank messages."
        actions={
          tab === "needs" && needs.length > 1 ? (
            <Button variant="secondary" onClick={() => actions.confirmAll.mutate()} disabled={actions.confirmAll.isPending}>
              <CheckCheck /> Confirm all
            </Button>
          ) : null
        }
      />
      <div className="flex max-w-3xl flex-col gap-4">
        <Tabs value={tab} onValueChange={(v) => setTab(v as "needs" | "match")}>
          <TabsList>
            <TabsTrigger value="needs">Needs review{needs.length ? ` (${needs.length})` : ""}</TabsTrigger>
            <TabsTrigger value="match">Couldn't match{match.length ? ` (${match.length})` : ""}</TabsTrigger>
          </TabsList>
        </Tabs>
        {query.isPending ? (
          <Skeleton className="h-64 rounded-xl" />
        ) : query.isError ? (
          <div className="flex flex-col items-start gap-3">
            <InlineMessage warn message="Review didn't load. Check your connection and try again." />
            <Button variant="secondary" onClick={() => void query.refetch()}>
              Try again
            </Button>
          </div>
        ) : tab === "needs" ? (
          needs.length ? (
            <ul className="flex flex-col gap-3">
              {needs.map((t) => (
                <NeedsReviewRow key={t.id} item={t} categories={categories} />
              ))}
            </ul>
          ) : (
            <EmptyState icon={Check} title="All caught up" body="Payments read from your bank messages show here until you confirm them." />
          )
        ) : match.length ? (
          <ul className="flex flex-col gap-3">
            {match.map((c) => (
              <CaptureRow key={c.id} capture={c} categories={categories} />
            ))}
          </ul>
        ) : (
          <EmptyState icon={MessageSquareText} title="Nothing waiting" body="Messages we couldn't match to an account or read for sure wait here for you." />
        )}
      </div>
    </>
  );
}

function Source({ capture }: { capture: Capture | null }) {
  if (!capture) return null;
  const Icon = capture.channel === "sms" ? MessageSquareText : Smartphone;
  return (
    <span className="inline-flex items-center gap-1 text-caption text-ink2">
      <Icon className="size-3.5" aria-hidden="true" />
      {capture.channel === "sms" ? "SMS" : "Notification"}
      {capture.bankName ? ` · ${capture.bankName}` : ""}
      {capture.last4 ? ` ••${capture.last4}` : ""}
    </span>
  );
}

function NeedsReviewRow({ item: t, categories }: { item: ReviewItem; categories: Category[] }) {
  const accounts = new Map((useQuery(accountsQuery).data ?? []).map((a) => [a.id, a]));
  const [categoryId, setCategoryId] = useState(t.categoryId ?? "");
  const [remember, setRemember] = useState(false);
  const { confirm } = useReviewActions();
  const { update, remove } = useTransactionActions();
  const category = categories.find((c) => c.id === categoryId);
  const kind = t.type === "income" ? "income" : "expense";

  const save = async () => {
    if (t.type !== "transfer" && categoryId && categoryId !== t.categoryId) await update.mutateAsync({ id: t.id, input: { categoryId } });
    confirm.mutate({ id: t.id, remember });
  };

  return (
    <li className="flex flex-col gap-3 rounded-xl bg-card p-4 ring-1 ring-line2">
      <div className="flex items-center gap-3">
        <CategoryToken category={category} transfer={t.type === "transfer"} />
        <div className="min-w-0 flex-1">
          <p className="truncate text-headline">{t.payee || category?.name || "Payment"}</p>
          <p className="truncate text-footnote text-ink2">
            {t.type === "income" ? "Received" : "Paid"} · {accounts.get(t.accountId)?.name ?? "Account"} · {dayLabel(t.localDate, localDate())}
          </p>
          <Source capture={t.capture} />
        </div>
        <p className={`tabular text-headline ${t.type === "income" ? "text-income" : ""}`}>
          {t.type === "income" ? "+" : "−"}
          {formatMoney(t.amount)}
        </p>
      </div>
      {t.type !== "transfer" ? (
        <div className="flex flex-wrap items-center gap-3">
          <select aria-label="Category" value={categoryId} onChange={(e) => setCategoryId(e.target.value)} className={selectClass}>
            {pickable(categories, kind).map((c) => (
              <option key={c.id} value={c.id}>
                {c.name}
              </option>
            ))}
          </select>
          {t.payee ? (
            <label className="flex items-center gap-2 text-footnote text-ink2">
              <input type="checkbox" checked={remember} onChange={(e) => setRemember(e.target.checked)} className="accent-[var(--t-link)]" />
              Always do this for {t.payee}
            </label>
          ) : null}
        </div>
      ) : null}
      <div className="flex flex-wrap gap-2">
        <Button onClick={() => void save()} disabled={confirm.isPending || update.isPending}>
          <Check /> Confirm
        </Button>
        <Button variant="ghost" onClick={() => remove.mutate(t)}>
          <X /> Not mine
        </Button>
        <Button variant="ghost" onClick={() => remove.mutate(t)}>
          Mark duplicate
        </Button>
      </div>
    </li>
  );
}

function CaptureRow({ capture: c, categories }: { capture: Capture; categories: Category[] }) {
  const live = (useQuery(accountsQuery).data ?? []).filter((a) => a.archivedAt === null);
  const kind = c.type ?? "expense";
  const [accountId, setAccountId] = useState(c.accountId ?? live[0]?.id ?? "");
  const [categoryId, setCategoryId] = useState(pickable(categories, kind)[0]?.id ?? "");
  const [error, setError] = useState<string>();
  const { resolve, discard } = useReviewActions();

  const create = () => {
    if (!c.amount || !c.type) return setError("This message has no amount to add. Discard it, or add the payment by hand.");
    resolve.mutate(
      { id: c.id, input: { transactionId: newId(), accountId, categoryId, type: c.type, amount: c.amount, payee: c.merchant, rememberDigits: true } },
      { onError: (e) => setError(e.message) },
    );
  };

  return (
    <li className="flex flex-col gap-3 rounded-xl bg-card p-4 ring-1 ring-line2">
      <div className="flex items-start gap-3">
        <div className="min-w-0 flex-1">
          <p className="truncate text-headline">{c.merchant || c.bankName || c.sender || "Bank message"}</p>
          <p className="text-footnote text-ink2">{c.reason ? REASON_TEXT[c.reason] : "Waiting"}</p>
          <Source capture={c} />
        </div>
        <p className="tabular text-headline">{c.amount ? `${c.type === "income" ? "+" : "−"}${formatMoney(c.amount, { currency: c.currency ?? undefined })}` : "—"}</p>
      </div>
      <div className="flex flex-wrap gap-2">
        <select aria-label="Account" value={accountId} onChange={(e) => setAccountId(e.target.value)} className={selectClass}>
          {live.map((a) => (
            <option key={a.id} value={a.id}>
              {a.name}
            </option>
          ))}
        </select>
        <select aria-label="Category" value={categoryId} onChange={(e) => setCategoryId(e.target.value)} className={selectClass}>
          {pickable(categories, kind).map((x) => (
            <option key={x.id} value={x.id}>
              {x.name}
            </option>
          ))}
        </select>
      </div>
      <InlineMessage warn message={error} />
      <div className="flex flex-wrap gap-2">
        <Button onClick={create} disabled={resolve.isPending}>
          <Check /> Add payment
        </Button>
        <Button variant="ghost" onClick={() => discard.mutate(c.id)}>
          <Trash2 /> Discard
        </Button>
      </div>
    </li>
  );
}
