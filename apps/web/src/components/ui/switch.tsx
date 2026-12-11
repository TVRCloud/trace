import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

/** An on/off switch (the recurring form's look): a button with role="switch". Label it with `aria-labelledby` or `aria-label`. */
export function Switch({ checked, onCheckedChange, className, ...props }: Omit<ComponentProps<"button">, "onChange"> & { checked: boolean; onCheckedChange: (on: boolean) => void }) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      onClick={() => onCheckedChange(!checked)}
      className={cn(
        "relative h-7 w-12 shrink-0 rounded-full outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40 disabled:opacity-50",
        checked ? "bg-primary" : "bg-line2",
        className,
      )}
      {...props}
    >
      <span className={cn("absolute top-0.5 left-0.5 size-6 rounded-full bg-card shadow transition-transform", checked && "translate-x-5")} />
    </button>
  );
}
