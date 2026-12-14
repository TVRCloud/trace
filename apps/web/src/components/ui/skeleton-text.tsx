import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

/**
 * A skeleton bar cut from real text: the words are there but transparent, so the bar takes the exact line height,
 * font size and wrapping of the text it stands for, at every window width. A skeleton built from these (inside the
 * same wrappers and `text-*` classes as the real content) is as tall as the real content, so nothing shifts when it
 * arrives (states.md section 2). `className` picks the colour (`bg-muted` on a card, `bg-hero-line` on a hero).
 */
export function SkeletonText({ className, children, ...props }: ComponentProps<"span">) {
  return (
    <span
      aria-hidden="true"
      data-slot="skeleton"
      className={cn("inline-block max-w-full select-none rounded-md bg-muted text-transparent motion-safe:animate-[pulse_1.5s_ease-in-out_infinite]", className)}
      {...props}
    >
      {children}
    </span>
  );
}
