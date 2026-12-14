import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

/** The class of a round icon control in a page header: 2.75rem (a comfortable target), a card with a hairline. */
export const HEADER_BUTTON = "grid size-11 shrink-0 place-items-center rounded-sm bg-card text-ink ring-1 ring-line2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40";

export function HeaderButton({ className, ...props }: ComponentProps<"button">) {
  return <button type="button" className={cn(HEADER_BUTTON, className)} {...props} />;
}
