import { type VariantProps, cva } from "class-variance-authority";
import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

const badgeVariants = cva("inline-flex shrink-0 items-center gap-1 rounded-full px-2.5 py-0.5 text-caption font-semibold whitespace-nowrap [&_svg]:size-3", {
  variants: {
    variant: {
      /** Quiet: a raised chip. */
      neutral: "bg-card2 text-ink2",
      /** The ember as text, for the one thing that should stand out (an admin, urgent). */
      accent: "bg-card2 text-link",
      /** A hairline only, for a state that is already obvious. */
      outline: "text-ink2 ring-1 ring-line2",
    },
  },
  defaultVariants: { variant: "neutral" },
});

/** A small label: a role, a state, a count. Never the only signal: it always carries words. */
function Badge({ className, variant, ...props }: ComponentProps<"span"> & VariantProps<typeof badgeVariants>) {
  return <span data-slot="badge" className={cn(badgeVariants({ variant }), className)} {...props} />;
}

export { Badge };
