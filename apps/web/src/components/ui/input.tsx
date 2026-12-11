import * as React from "react"
import { cn } from "@/lib/utils"
import { FIELD_FRAME } from "./field-frame"

function Input({ className, type, ...props }: React.ComponentProps<"input">) {
  return (
    <input
      type={type}
      data-slot="input"
      className={cn(
        "h-12 w-full min-w-0 rounded-md bg-card2 px-4 text-body text-ink placeholder:text-ink3 disabled:pointer-events-none disabled:opacity-50",
        FIELD_FRAME,
        className
      )}
      {...props}
    />
  )
}

export { Input }
