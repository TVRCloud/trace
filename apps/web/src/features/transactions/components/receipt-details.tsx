import type { Transaction } from "@trace/shared/transactions";
import { CircleCheck, CircleDashed } from "lucide-react";
import type { ReactNode } from "react";
import { ReferenceCopy } from "./reference-copy";

/**
 * The receipt's lines under the hero: labels in one column, values in the next, quiet hairlines between. Lines with
 * nothing to say are left out. `categoryContext` is the category's month so far, when it is already known.
 */
export function ReceiptDetails({
  transaction: t,
  categoryName,
  categoryContext,
  source,
  changed,
}: {
  transaction: Transaction;
  categoryName?: string;
  categoryContext: string | null;
  source: string;
  /** "Today, 3:10 pm" when it was changed after it was added. */
  changed: string | null;
}) {
  return (
    <dl className="grid grid-cols-[max-content_minmax(0,1fr)] gap-x-6 text-body-sm">
      {t.type === "transfer" ? null : (
        <Line label="Category">
          {categoryName ?? "Other"}
          {categoryContext ? <span className="block text-footnote text-ink2">{categoryContext}</span> : null}
        </Line>
      )}
      {t.note ? (
        <Line label="Note">
          <span className="whitespace-pre-wrap break-words">{t.note}</span>
        </Line>
      ) : null}
      <Line label="Added">{source}</Line>
      {t.reviewStatus ? (
        <Line label="Review">
          <span className="inline-flex items-center gap-1.5">
            {t.reviewStatus === "unreviewed" ? (
              <>
                <CircleDashed className="size-4 text-amber" aria-hidden="true" /> Waiting for you to confirm
              </>
            ) : (
              <>
                <CircleCheck className="size-4 text-income" aria-hidden="true" /> Confirmed
              </>
            )}
          </span>
        </Line>
      ) : null}
      {changed ? <Line label="Last changed">{changed}</Line> : null}
      <Line label="Reference">
        <ReferenceCopy id={t.id} />
      </Line>
    </dl>
  );
}

function Line({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="col-span-2 grid grid-cols-subgrid border-t border-line2 py-3 first:border-t-0">
      <dt className="text-ink2">{label}</dt>
      <dd className="min-w-0 text-ink">{children}</dd>
    </div>
  );
}
