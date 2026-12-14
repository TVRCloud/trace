import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

/**
 * A row of stat tiles that fits the width: as many as fit at 12rem each, then wraps. `phoneCols` keeps 2 or 3
 * compact tiles side by side on a phone (use `density="compact"` on them).
 */
export function StatStrip({ children, phoneCols, className, ...props }: { children: ReactNode; phoneCols?: 2 | 3; className?: string; "aria-label"?: string }) {
  return (
    <div
      className={cn(
        "grid gap-4.5",
        phoneCols === 3 && "grid-cols-3 gap-2 sm:gap-4.5",
        phoneCols === 2 && "grid-cols-2 gap-2 sm:gap-4.5",
        phoneCols ? "sm:grid-cols-[repeat(auto-fit,minmax(min(100%,12rem),1fr))]" : "grid-cols-[repeat(auto-fit,minmax(min(100%,12rem),1fr))]",
        className,
      )}
      {...props}
    >
      {children}
    </div>
  );
}
