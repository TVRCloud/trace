import { X } from "lucide-react";
import type { ReactNode } from "react";
import { Button } from "@/components/ui/button";
import type { UnsavedGate } from "@/hooks/use-unsaved-gate";
import { DiscardNotice } from "./discard-notice";

/**
 * The opened item in the space beside or instead of the list (wide windows): a card that stays in view while the list
 * scrolls, with a title, a close button and the content. `gate` makes closing ask first when the form has unsaved edits.
 */
export function DetailPanel({
  title,
  description,
  onClose,
  gate,
  children,
}: {
  title: string;
  description?: string;
  onClose: () => void;
  gate: UnsavedGate;
  children: ReactNode;
}) {
  return (
    <aside aria-label={title} className="sticky top-6 max-h-[calc(100dvh-3rem)] overflow-y-auto rounded-xl bg-card p-5 ring-1 ring-line2">
      <header className="mb-4 flex items-start justify-between gap-3">
        <div className="min-w-0">
          <h2 className="text-title2">{title}</h2>
          {description ? <p className="text-body-sm text-ink2">{description}</p> : null}
        </div>
        <Button type="button" variant="ghost" size="icon" aria-label="Close" onClick={() => gate.ask(onClose)}>
          <X />
        </Button>
      </header>
      {gate.confirming ? <DiscardNotice onKeep={gate.keep} onDiscard={gate.discard} /> : null}
      {children}
    </aside>
  );
}
