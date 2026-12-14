import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

/** The top row of a list card: what the list holds (with its count) on the left, its filters or search on the right, wrapping under on a narrow window. */
export function ListCardHeader({ caption, children }: { caption: ReactNode; children?: ReactNode }) {
  return (
    <div className={cn("flex flex-wrap items-center justify-between gap-x-4 gap-y-3 border-b border-line2 px-5 py-3", children && "min-h-17")}>
      <p className="tabular min-w-0 text-footnote text-ink2" aria-live="polite">
        {caption}
      </p>
      {children ? <div className="flex w-full min-w-0 flex-wrap items-center gap-2 sm:w-auto">{children}</div> : null}
    </div>
  );
}
