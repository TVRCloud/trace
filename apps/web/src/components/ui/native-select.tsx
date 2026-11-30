import { ChevronDown } from "lucide-react";
import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

const shapes = {
  /** A form field: full width, same height and fill as Input. */
  field: { wrap: "flex w-full", select: "h-12 w-full rounded-md bg-card2 pl-4 pr-11 text-body" },
  /** A field inside a row of controls: the width of its longest option. */
  inline: { wrap: "inline-flex", select: "h-12 min-w-40 rounded-md bg-card2 pl-4 pr-11 text-body" },
  /** A filter pill above a list. */
  pill: { wrap: "inline-flex", select: "h-10 rounded-full bg-card pl-4 pr-10 text-footnote font-semibold ring-1 ring-line2" },
} as const;

/**
 * The browser's own select (best on phones, keyboard and screen readers), drawn the Trace way: one height, our
 * chevron and focus ring, nothing left to the platform's default look.
 */
export function NativeSelect({ variant = "field", className, children, ...props }: Omit<ComponentProps<"select">, "size"> & { variant?: keyof typeof shapes }) {
  const shape = shapes[variant];
  return (
    <span className={cn("relative", shape.wrap)}>
      <select
        data-slot="native-select"
        className={cn(
          "peer min-w-0 cursor-pointer appearance-none truncate text-ink outline-none transition-[box-shadow] duration-150 focus-visible:ring-3 focus-visible:ring-ring/40 disabled:cursor-not-allowed disabled:opacity-50",
          shape.select,
          className,
        )}
        {...props}
      >
        {children}
      </select>
      <ChevronDown aria-hidden="true" className="pointer-events-none absolute end-3.5 top-1/2 size-4 -translate-y-1/2 text-ink2 peer-disabled:opacity-50" />
    </span>
  );
}
