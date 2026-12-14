import { cn } from "@/lib/utils"

const TONES = { card: "bg-muted", hero: "bg-hero-line" } as const

// A slow opacity pulse (1.5 s) that holds still under reduce motion (states.md section 2). `tone="hero"` is for a hero surface.
function Skeleton({ className, tone = "card", ...props }: React.ComponentProps<"div"> & { tone?: keyof typeof TONES }) {
  return (
    <div
      data-slot="skeleton"
      className={cn("rounded-md motion-safe:animate-[pulse_1.5s_ease-in-out_infinite]", TONES[tone], className)}
      {...props}
    />
  )
}

export { Skeleton }
