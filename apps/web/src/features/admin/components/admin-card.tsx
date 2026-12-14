import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

/** The console's one surface: a raised card with a hairline. Tables sit in it edge to edge; forms add their own padding. */
export function AdminCard({ className, ...props }: ComponentProps<"section">) {
  return <section className={cn("min-w-0 rounded-lg bg-card ring-1 ring-line2", className)} {...props} />;
}
