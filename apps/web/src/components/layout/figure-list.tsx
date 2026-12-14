import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

/** Label and figure pairs: a small label above a figure in Bricolage (tabular). `onHero` is for a hero surface (the labels follow its muted ink). Values arrive formatted and masked. */
export function FigureList({ items, onHero = false, className, ...props }: { items: { label: string; value: string }[]; onHero?: boolean } & Omit<ComponentProps<"dl">, "children">) {
  return (
    <dl className={cn("grid grid-cols-[repeat(auto-fit,minmax(min(100%,8rem),1fr))] gap-x-5 gap-y-3", className)} {...props}>
      {items.map((item) => (
        <div key={item.label} className="min-w-0">
          <dt className={cn("text-footnote", onHero ? "text-hero-ink2" : "text-ink2")}>{item.label}</dt>
          <dd className="tabular font-display text-title3">{item.value}</dd>
        </div>
      ))}
    </dl>
  );
}
