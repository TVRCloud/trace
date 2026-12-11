import { X } from "lucide-react";
import { type ReactNode, useLayoutEffect, useRef } from "react";
import { Button } from "@/components/ui/button";
import { useStickyFit } from "@/hooks/use-sticky-fit";
import type { UnsavedGate } from "@/hooks/use-unsaved-gate";
import { DiscardNotice } from "./discard-notice";

/**
 * The opened item in the space beside or instead of the list (wide windows): a card that stays in view while the list
 * scrolls, with a title, a close button and the content. `gate` makes closing ask first when the form has unsaved edits.
 *
 * Scroll model (design.md, Layout): the page scrolls; the panel is sticky, never taller than what is left of the window,
 * scrolls its own content and keeps that scroll to itself (overscroll-contain), so the list behind never moves while
 * the panel is scrolled. Render it as a direct child of the page grid: a sticky element only sticks inside its parent.
 * The title, close button and "Your edits will be lost" stay pinned at the panel's top while its content scrolls, so
 * the question is seen even when it is asked with the form scrolled down (opening another row).
 * `itemKey` names the opened item; a different one starts the panel at its top again.
 */
export function DetailPanel({
  title,
  description,
  onClose,
  gate,
  itemKey,
  children,
}: {
  title: string;
  description?: string;
  onClose: () => void;
  gate: UnsavedGate;
  itemKey?: string;
  children: ReactNode;
}) {
  const ref = useRef<HTMLElement>(null);
  useStickyFit(ref);
  // Opening another item while this one was scrolled down starts the new one at its top.
  useLayoutEffect(() => {
    ref.current?.scrollTo({ top: 0 });
  }, [itemKey]);
  return (
    <aside
      ref={ref}
      aria-label={title}
      className="sticky top-6 overflow-y-auto overscroll-contain rounded-xl bg-card px-5 pb-5 ring-1 ring-line2"
      style={{ maxHeight: "calc(100dvh - var(--panel-top, 1.5rem) - 1.5rem)" }}
    >
      <header className="sticky top-0 z-10 bg-card pt-5 pb-4">
        <div className="flex items-start justify-between gap-3">
          <div className="min-w-0">
            <h2 className="text-title2">{title}</h2>
            {description ? <p className="text-body-sm text-ink2">{description}</p> : null}
          </div>
          <Button type="button" variant="ghost" size="icon" aria-label="Close" onClick={() => gate.ask(onClose)}>
            <X />
          </Button>
        </div>
        {gate.confirming ? <DiscardNotice className="mt-3 mb-0" onKeep={gate.keep} onDiscard={gate.discard} /> : null}
      </header>
      {children}
    </aside>
  );
}
