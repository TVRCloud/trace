import { Check } from "lucide-react";
import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

/**
 * One row of the first steps: a numbered disc (a tick once done, ember for the next one), what to do and why, and the
 * action. The list itself carries the number for screen readers; "Done" is said in words.
 */
export function FirstStep({ number, title, body, done = false, next = false, optional = false, action }: { number: number; title: string; body: string; done?: boolean; next?: boolean; optional?: boolean; action?: ReactNode }) {
  return (
    <li className="flex flex-wrap items-center gap-x-4 gap-y-2.5 border-t border-line2 py-4">
      <span aria-hidden="true" className={cn("tabular grid size-9 shrink-0 place-items-center rounded-full text-footnote font-semibold", done ? "bg-income text-card" : next ? "bg-hero text-on-hero" : "bg-card2 text-ink")}>
        {done ? <Check className="size-[1.125rem]" strokeWidth={2.6} /> : number}
      </span>
      <div className="min-w-0 flex-1 basis-56">
        <h3 className={cn("font-sans text-headline", done ? "text-ink2" : "text-ink")}>
          {done ? <span className="sr-only">Done: </span> : null}
          {title}
          {optional ? <span className="ml-2 rounded-chip bg-card2 px-2 py-0.5 align-middle text-caption2 font-medium text-ink2">Optional</span> : null}
        </h3>
        <p className="text-footnote text-ink2">{body}</p>
      </div>
      {action ? <div className="ml-auto">{action}</div> : null}
    </li>
  );
}
