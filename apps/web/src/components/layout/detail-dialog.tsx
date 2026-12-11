import type { ReactNode } from "react";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import type { UnsavedGate } from "@/hooks/use-unsaved-gate";
import { DiscardNotice } from "./discard-notice";

/**
 * The opened item in a dialog (a bottom sheet on a phone): used where a window is too narrow for a side panel.
 * `gate` makes Escape and a click outside ask first. Nothing renders while `open` is false.
 */
export function DetailDialog({
  open,
  title,
  description,
  onClose,
  gate,
  children,
}: {
  open: boolean;
  title: string;
  description?: string;
  onClose: () => void;
  gate: UnsavedGate;
  children: ReactNode;
}) {
  return (
    <Dialog open={open} onOpenChange={(next) => (next ? null : gate.ask(onClose))}>
      {open ? (
        <DialogContent className="max-h-[92dvh] w-[min(100%-2rem,34rem)] overflow-y-auto overscroll-contain sm:max-w-[34rem] max-sm:top-auto max-sm:bottom-0 max-sm:w-full max-sm:max-w-full max-sm:translate-y-0 max-sm:rounded-b-none">
          <DialogHeader>
            <DialogTitle className="text-title2">{title}</DialogTitle>
            <DialogDescription className={description ? "text-body-sm text-ink2" : "sr-only"}>{description ?? title}</DialogDescription>
          </DialogHeader>
          {gate.confirming ? <DiscardNotice onKeep={gate.keep} onDiscard={gate.discard} /> : null}
          {children}
        </DialogContent>
      ) : null}
    </Dialog>
  );
}
