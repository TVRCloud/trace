import * as React from "react"
import { cn } from "@/lib/utils"
import { FIELD_FRAME } from "./field-frame"

function Textarea({ className, ...props }: React.ComponentProps<"textarea">) {
  return (
    <textarea
      data-slot="textarea"
      className={cn(
        "flex field-sizing-content min-h-24 w-full rounded-md bg-card2 px-4 py-3 text-body text-ink placeholder:text-ink3 disabled:cursor-not-allowed disabled:opacity-50",
        FIELD_FRAME,
        className
      )}
      {...props}
    />
  )
}

export { Textarea }
