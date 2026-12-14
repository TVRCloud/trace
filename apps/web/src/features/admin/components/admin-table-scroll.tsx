import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

/**
 * Holds a long table so its header stays in view: the box scrolls (both ways) and the header cells stick to its top. The
 * table's own sideways scroller is switched off so this box is the one that scrolls. A scrollable region takes focus so
 * the keyboard can scroll it, and it is named for screen readers.
 */
export function AdminTableScroll({ label, className, ...props }: Omit<ComponentProps<"div">, "aria-label"> & { label: string }) {
  return (
    <div
      role="region"
      aria-label={label}
      tabIndex={0}
      className={cn(
        "max-h-[min(70dvh,44rem)] overflow-auto overscroll-contain outline-none focus-visible:ring-3 focus-visible:ring-ring/40 focus-visible:ring-inset",
        "[&_[data-slot=table-container]]:overflow-visible [&_th]:sticky [&_th]:top-0 [&_th]:z-10 [&_th]:bg-card [&_th]:shadow-[0_1px_0_var(--color-line2)]",
        className,
      )}
      {...props}
    />
  );
}
