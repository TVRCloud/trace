import { Card } from "@/components/layout/card";
import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

/** The filters above a list: one calm bar in the card surface, search first, selects after, wrapping on narrow windows. */
export function AdminToolbar({ className, ...props }: ComponentProps<"div">) {
  return <Card as="div" padding="list" role="group" className={cn("flex flex-wrap items-center gap-2", className)} {...props} />;
}
