import * as React from "react"
import { cva, type VariantProps } from "class-variance-authority"
import { cn } from "@/lib/utils"
import { Slot } from "radix-ui"

// Trace buttons (design system): pill shape; primary is monochrome (black in
// light, off-white in dark); the ember accent is only ever text (`link`).
// Heights: 44 minimum tap target, 56 for the main action (sizes.button).
const buttonVariants = cva(
  "group/button inline-flex shrink-0 items-center justify-center gap-2 rounded-full border border-transparent whitespace-nowrap transition-[transform,background-color,color,opacity] duration-150 ease-settle outline-none select-none focus-visible:ring-3 focus-visible:ring-ring/40 active:not-aria-[haspopup]:scale-[0.98] disabled:pointer-events-none disabled:opacity-50 aria-invalid:border-destructive [&_svg]:pointer-events-none [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4.5",
  {
    variants: {
      variant: {
        default: "bg-primary text-primary-foreground hover:bg-primary/88",
        secondary: "bg-card2 text-ink hover:bg-[color-mix(in_oklch,var(--t-card2),var(--t-ink)_6%)]",
        outline: "border-line bg-transparent text-ink hover:bg-card2",
        ghost: "text-ink hover:bg-card2",
        destructive: "bg-destructive/12 text-destructive hover:bg-destructive/20",
        link: "h-auto rounded-sm px-0 text-link underline-offset-4 hover:underline",
      },
      size: {
        default: "h-11 px-5 text-subhead",
        sm: "h-9 pointer-coarse:h-11 px-4 text-footnote font-semibold",
        lg: "h-14 px-7 text-label",
        icon: "size-11",
        "icon-sm": "size-9 pointer-coarse:size-11",
      },
    },
    defaultVariants: {
      variant: "default",
      size: "default",
    },
  }
)

function Button({
  className,
  variant = "default",
  size = "default",
  asChild = false,
  ...props
}: React.ComponentProps<"button"> &
  VariantProps<typeof buttonVariants> & {
    asChild?: boolean
  }) {
  const Comp = asChild ? Slot.Root : "button"

  return (
    <Comp
      data-slot="button"
      data-variant={variant}
      data-size={size}
      className={cn(buttonVariants({ variant, size, className }))}
      {...props}
    />
  )
}

export { Button, buttonVariants }
