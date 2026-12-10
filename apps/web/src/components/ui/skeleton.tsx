import { cn } from "@/lib/utils"

// A slow opacity pulse (1.5 s) that holds still under reduce motion (states.md section 2).
function Skeleton({ className, ...props }: React.ComponentProps<"div">) {
  return (
    <div
      data-slot="skeleton"
      className={cn("rounded-md bg-muted motion-safe:animate-[pulse_1.5s_ease-in-out_infinite]", className)}
      {...props}
    />
  )
}

export { Skeleton }
