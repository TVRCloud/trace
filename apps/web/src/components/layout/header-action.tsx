import type { ComponentProps, ReactNode } from "react";
import { Button } from "@/components/ui/button";
import { cn } from "@/lib/utils";

/** What makes a header button fold to an icon: under 42rem of header width (a phone) its label goes screen-reader only and it is a 2.75rem square. Only meaningful inside `PageHeader` (the header is the container). */
export const HEADER_ACTION_FOLD = "@max-2xl:w-11 @max-2xl:px-0";
export const HEADER_ACTION_LABEL = "@max-2xl:sr-only";

/** A `PageHeader` action that shows its icon and label, and on a phone only the icon (the label stays for screen readers). */
export function HeaderAction({ icon, label, className, ...props }: { icon: ReactNode; label: string } & Omit<ComponentProps<typeof Button>, "children">) {
  return (
    <Button className={cn(HEADER_ACTION_FOLD, className)} {...props}>
      {icon}
      <span className={HEADER_ACTION_LABEL}>{label}</span>
    </Button>
  );
}
