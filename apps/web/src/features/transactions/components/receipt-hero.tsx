import type { Category } from "@trace/shared/categories";
import { signedAmount } from "@trace/shared/money-display";
import type { Transaction } from "@trace/shared/transactions";
import { CircleDashed } from "lucide-react";
import { CategoryToken } from "@/components/brand/category-token";
import { cn } from "@/lib/utils";
import { transactionTitle } from "@/utils/transaction-title";
import { WAITING_TEXT, spokenFigure } from "../utils/transaction-view";

/**
 * The top of the receipt: a small centred hero. The category token, what it was for, the amount set large (its
 * direction is the sign, and a screen reader hears it in words), and one line with when it happened and, while a
 * captured payment waits, its review state.
 */
export function ReceiptHero({ transaction: t, category, when, waiting }: { transaction: Transaction; category?: Category; when: string; waiting: boolean }) {
  return (
    <header className="flex flex-col items-center gap-0.5 text-center">
      <CategoryToken category={category} transfer={t.type === "transfer"} className="mb-2 size-12" />
      <h3 className="max-w-full truncate font-sans text-headline text-ink">{transactionTitle(t, category)}</h3>
      <p className={cn("tabular my-1 font-display text-figure leading-none", t.type === "income" ? "text-income" : "text-ink")}>
        <span aria-hidden="true">{signedAmount(t.type, t.amount)}</span>
        <span className="sr-only">{spokenFigure(t)}</span>
      </p>
      <p className="flex flex-wrap items-center justify-center gap-x-2 text-footnote text-ink2">
        <time dateTime={new Date(t.occurredAt).toISOString()}>{when}</time>
        {waiting ? (
          <>
            <span aria-hidden="true" className="size-[3px] rounded-full bg-ink3" />
            <span className="inline-flex items-center gap-1 text-amber">
              <CircleDashed className="size-3.5" aria-hidden="true" /> {WAITING_TEXT}
            </span>
          </>
        ) : null}
      </p>
    </header>
  );
}
