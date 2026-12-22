import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

type Option<T extends string> = { value: T; label: string; icon?: ReactNode };

const SIZES = { xs: "h-7 text-footnote", sm: "h-9 text-footnote", md: "h-11 text-subhead" } as const;

/**
 * A pill choice of one (`role="radiogroup"`): a `card2` track, the picked option a `primary` pill (`iconOnly` for icon-only options). Keyboard comes
 * from `useRadioKeys` (one tab stop, arrow keys, Home and End), so it is not repeated here. `instant` marks a
 * choice that saves at once: the arrows only move focus and Space or Enter chooses. For switching what a page
 * shows use `Tabs`.
 */
export function Segmented<T extends string>({
  label,
  value,
  options,
  onChange,
  size = "md",
  fill = false,
  instant = false,
  busy,
  disabled,
  iconOnly = false,
  className,
}: {
  label: string;
  value: T;
  options: Option<T>[];
  onChange: (value: T) => void;
  size?: keyof typeof SIZES;
  /** Stretch to the full width, options sharing it equally. */
  fill?: boolean;
  instant?: boolean;
  /** A save is running for this choice. */
  busy?: boolean;
  disabled?: boolean;
  /** Show only each option's icon; the label stays as its accessible name. */
  iconOnly?: boolean;
  className?: string;
}) {
  return (
    <div
      role="radiogroup"
      data-radio-focus={instant ? "" : undefined}
      aria-label={label}
      aria-busy={busy || undefined}
      className={cn("flex items-center gap-1 rounded-full bg-card2 p-1", fill ? "w-full" : "w-fit max-w-full", className)}
    >
      {options.map((option) => {
        const on = option.value === value;
        return (
          <button
            key={option.value}
            type="button"
            role="radio"
            aria-checked={on}
            aria-label={iconOnly ? option.label : undefined}
            disabled={disabled}
            onClick={() => onChange(option.value)}
            className={cn(
              "inline-flex items-center justify-center gap-1.5 min-w-0 rounded-full px-3 text-center leading-tight font-semibold outline-none sm:px-4 transition-colors disabled:opacity-60 focus-visible:ring-3 focus-visible:ring-ring/40 [&_svg]:size-4 [&_svg]:shrink-0",
              SIZES[size],
              iconOnly && "px-2.5 sm:px-2.5",
              fill && "flex-1",
              on ? "bg-primary text-primary-foreground" : "text-ink2 hover:text-ink",
            )}
          >
            {option.icon}
            {iconOnly ? null : option.label}
          </button>
        );
      })}
    </div>
  );
}
