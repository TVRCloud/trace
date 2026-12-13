import type { Category } from "@trace/shared/categories";
import type { Transaction } from "@trace/shared/transactions";
import { CategoryToken } from "@/components/brand/category-token";
import { HeroSurface } from "@/components/brand/hero-surface";
import { cn } from "@/lib/utils";
import { DIRECTION, signedFigure } from "../utils/transaction-view";
import { transactionTitle } from "./transaction-row";

/**
 * The top of the receipt, the one bold thing in the detail: what it was for with its category token, the direction
 * in words ("Spent"), the amount set large, and when it happened in the person's time zone.
 */
export function ReceiptHero({ transaction: t, category, when }: { transaction: Transaction; category?: Category; when: string }) {
  const transfer = t.type === "transfer";
  // The line under the title: the category when the title is what it was for; transfers say where the money stayed.
  const subtitle = transfer ? "Between your accounts" : t.payee ? (category?.name ?? "Other") : null;
  return (
    <HeroSurface className="p-5 sm:p-6">
      <div className="flex items-center gap-3">
        <CategoryToken category={category} transfer={transfer} className="size-10" />
        <div className="min-w-0">
          <h3 className="truncate font-sans text-headline text-hero-ink">{transactionTitle(t, category)}</h3>
          {subtitle ? <p className="truncate text-footnote text-hero-ink2">{subtitle}</p> : null}
        </div>
      </div>
      <p className="mt-6 text-subhead text-hero-ink2">{DIRECTION[t.type]}</p>
      <p className={cn("tabular mt-1 font-display text-figure leading-none", t.type === "income" ? "text-income" : "text-hero-ink")}>{signedFigure(t)}</p>
      <p className="mt-3 text-footnote text-hero-ink2">
        <time dateTime={new Date(t.occurredAt).toISOString()}>{when}</time>
      </p>
    </HeroSurface>
  );
}
