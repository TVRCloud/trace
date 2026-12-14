import type { ComponentProps } from "react";
import { Card } from "@/components/layout/card";
import { cn } from "@/lib/utils";

/** The filters above a list: one calm bar in the card surface (list padding), controls first-to-last in a row that wraps on narrow windows. */
export function Toolbar({ className, ...props }: ComponentProps<"div">) {
  return <Card as="div" padding="list" role="group" className={cn("flex flex-wrap items-center gap-2", className)} {...props} />;
}
