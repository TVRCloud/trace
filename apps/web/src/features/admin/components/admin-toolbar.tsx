import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

/** The filters above a list: one calm bar in the card surface, search first, selects after, wrapping on narrow windows. */
export function AdminToolbar({ className, ...props }: ComponentProps<"div">) {
  return <div role="group" className={cn("flex flex-wrap items-center gap-2 rounded-lg bg-card p-2 ring-1 ring-line2", className)} {...props} />;
}
