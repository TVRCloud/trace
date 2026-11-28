import * as React from "react"
import { cn } from "cn"

function Input({ className, type, ...props }: React.ComponentProps<"input">) {
  return (
    <input
      type={type}
      data-slot="input"
      className={cn(
        "h-12 w-full min-w-0 rounded-md border border-transparent bg-card2 px-4 text-[17px] tracking-[-0.02em] text-ink transition-[border-color,box-shadow] duration-150 outline-none placeholder:text-ink3 focus-visible:border-link/60 focus-visible:ring-3 focus-visible:ring-link/20 disabled:pointer-events-none disabled:opacity-50 aria-invalid:border-destructive/70 aria-invalid:ring-3 aria-invalid:ring-destructive/15",
        className
      )}
      {...props}
    />
  )
}

export { Input }
