import { Link } from "@tanstack/react-router";
import { SearchX } from "lucide-react";
import { type ReactNode, useEffect, useRef } from "react";
import { Button } from "@/components/ui/button";
import { IconTile } from "./icon-tile";

/**
 * A 404 (states.md section 3): an unknown address, or an item deleted on
 * another device. Never a dead end: a way back, or home. Focus moves to the
 * heading so a screen reader hears what happened.
 */
export function NotFound({
  title = "This page doesn't exist",
  body = "It may have moved or been deleted.",
  action,
}: {
  title?: string;
  body?: string;
  /** The way out; Go home when not given. */
  action?: ReactNode;
}) {
  const heading = useRef<HTMLHeadingElement>(null);
  useEffect(() => heading.current?.focus(), []);
  return (
    <section className="mx-auto flex max-w-[44ch] flex-col items-center gap-2 px-6 py-[clamp(3rem,10vh,6rem)] text-center">
      <IconTile icon={SearchX} />
      <h1 ref={heading} tabIndex={-1} className="text-title1 outline-none">
        {title}
      </h1>
      <p className="text-body-sm text-ink2">{body}</p>
      <div className="mt-3">
        {action ?? (
          <Button asChild size="lg">
            <Link to="/">Go home</Link>
          </Button>
        )}
      </div>
    </section>
  );
}
