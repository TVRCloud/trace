import { ArrowDownRight, ArrowUpRight } from "lucide-react";
import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

const TONES = {
  good: "bg-income/10 text-income",
  bad: "bg-expense/10 text-expense",
  warn: "bg-amber/10 text-amber",
  quiet: "bg-card2 text-ink2",
  /** On the ember tile. */
  onEmber: "bg-fixed-white/30 text-on-hero",
} as const;

/**
 * The small tinted chip beside a figure: an arrow for the way it moved (`direction`) and a short text ("12%",
 * "3 due"). The tone says whether that move is good news; the arrow and the text always say it too, never colour alone.
 */
export function DeltaChip({ tone, direction, children, className }: { tone: keyof typeof TONES; direction?: "up" | "down"; children: ReactNode; className?: string }) {
  const Icon = direction === "down" ? ArrowDownRight : ArrowUpRight;
  return (
    <span className={cn("tabular inline-flex shrink-0 items-center gap-0.5 rounded-chip px-2 py-0.5 text-caption2 font-bold", TONES[tone], className)}>
      {direction ? <Icon className="size-3" strokeWidth={2.6} aria-hidden="true" /> : null}
      {children}
    </span>
  );
}
