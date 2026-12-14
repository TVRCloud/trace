import type { ReactNode } from "react";

/**
 * The top line of a card: the title (`h2`, named by `id` for the card's `aria-labelledby`), a count right after it,
 * a quiet `meta` line and the card's one `action` (a `TextLink`) at the end.
 */
export function CardHeader({
  id,
  title,
  count,
  meta,
  action,
  focusable = false,
}: {
  id?: string;
  title: string;
  count?: ReactNode;
  meta?: ReactNode;
  action?: ReactNode;
  /** The title can take focus (a section list moves it there, as in Settings). */
  focusable?: boolean;
}) {
  return (
    <div className="flex items-baseline justify-between gap-3">
      <div className="flex min-w-0 items-baseline gap-2">
        <h2 id={id} tabIndex={focusable ? -1 : undefined} className={focusable ? "scroll-mt-6 text-headline outline-none" : "text-headline"}>
          {title}
        </h2>
        {count !== undefined && count !== null ? <span className="tabular text-footnote text-ink2">{count}</span> : null}
      </div>
      <div className="flex min-w-0 items-baseline justify-end gap-3">
        {meta ? <span className="min-w-0 text-right text-footnote text-ink2">{meta}</span> : null}
        {action ? <span className="shrink-0">{action}</span> : null}
      </div>
    </div>
  );
}
