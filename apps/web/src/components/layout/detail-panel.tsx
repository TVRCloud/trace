import { X } from "lucide-react";
import type { ReactNode } from "react";
import { Button } from "@/components/ui/button";
import { useCloseGuard } from "@/hooks/use-close-guard";
import { DiscardNotice } from "./discard-notice";

/**
 * The opened item in the space beside or instead of the list (wide windows): a card that stays in view while the list
 * scrolls, with a title, a close button and the content. `unsaved` makes closing ask first.
 */
export function DetailPanel({
  title,
  description,
  onClose,
  unsaved = false,
  children,
}: {
  title: string;
  description?: string;
  onClose: () => void;
  unsaved?: boolean;
  children: ReactNode;
}) {
  const guard = useCloseGuard(unsaved, onClose);
  return (
    <aside aria-label={title} className="sticky top-6 max-h-[calc(100dvh-3rem)] overflow-y-auto rounded-xl bg-card p-5 ring-1 ring-line2">
      <header className="mb-4 flex items-start justify-between gap-3">
        <div className="min-w-0">
          <h2 className="text-title2">{title}</h2>
          {description ? <p className="text-body-sm text-ink2">{description}</p> : null}
        </div>
        <Button type="button" variant="ghost" size="icon" aria-label="Close" onClick={guard.request}>
          <X />
        </Button>
      </header>
      {guard.confirming ? <DiscardNotice onKeep={guard.keep} onDiscard={guard.discard} /> : null}
      {children}
    </aside>
  );
}
