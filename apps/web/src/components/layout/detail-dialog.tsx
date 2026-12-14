import { X } from "lucide-react";
import { type ReactNode, useLayoutEffect, useRef } from "react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogClose, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import type { UnsavedGate } from "@/hooks/use-unsaved-gate";
import { DiscardNotice } from "./discard-notice";

/**
 * The opened item (a transaction, budget, bill, account, category), the one container at every width, so the page
 * behind never changes layout when an item opens or closes. A modal dialog that is a bottom sheet on a phone, a
 * centred dialog from 40rem and a right-hand sheet from 64rem (inset 0.6rem like the floating sidebar, full height,
 * slides in from the right). Title, description, close button and "Your edits will be lost" stay pinned at the top
 * while the content scrolls inside, keeping that scroll from the page (overscroll-contain).
 * `gate` makes the close button, Escape and a click outside ask first when the form has unsaved edits. `itemKey` names
 * the opened item; a different one starts the content at its top. Nothing renders while `open` is false.
 */
export function DetailDialog({
  open,
  title,
  description,
  onClose,
  gate,
  itemKey,
  children,
}: {
  open: boolean;
  title: string;
  description?: string;
  onClose: () => void;
  gate: UnsavedGate;
  itemKey?: string;
  children: ReactNode;
}) {
  const scroller = useRef<HTMLDivElement>(null);
  // Opening another item while this one was scrolled down starts the new one at its top.
  useLayoutEffect(() => {
    scroller.current?.scrollTo({ top: 0 });
  }, [itemKey]);
  return (
    <Dialog open={open} onOpenChange={(next) => (next ? null : gate.ask(onClose))}>
      {open ? (
        <DialogContent
          showCloseButton={false}
          // A light dim, no blur: the page stays readable beside the right-hand sheet.
          overlayClassName="bg-black/20 supports-backdrop-filter:backdrop-blur-none"
          className={[
            "flex max-h-[92dvh] w-[min(100%-2rem,34rem)] flex-col gap-0 overflow-hidden p-0 sm:max-w-[34rem]",
            "max-sm:top-auto max-sm:bottom-0 max-sm:w-full max-sm:max-w-full max-sm:translate-y-0 max-sm:rounded-b-none",
            // From 64rem: a right-hand sheet, inset like the floating sidebar, sliding in from the right.
            "lg:top-[0.6rem] lg:right-[0.6rem] lg:bottom-[0.6rem] lg:left-auto lg:h-auto lg:max-h-none lg:w-[clamp(24rem,32vw,34rem)] lg:max-w-none lg:translate-x-0 lg:translate-y-0 lg:rounded-lg lg:bg-card lg:ring-line2",
            "lg:shadow-[0_1.25rem_2.5rem_-0.5rem_var(--t-panel-shadow)] lg:duration-(--t-motion-base) lg:ease-(--t-ease-settle)",
            "lg:data-open:zoom-in-100 lg:data-open:slide-in-from-right-full lg:data-closed:zoom-out-100 lg:data-closed:slide-out-to-right-full",
          ].join(" ")}
        >
          <div className="shrink-0 px-5 pt-5 pb-4 max-sm:px-4">
            <DialogHeader className="pr-11">
              <DialogTitle className="text-title2">{title}</DialogTitle>
              <DialogDescription className={description ? "text-body-sm text-ink2" : "sr-only"}>{description ?? title}</DialogDescription>
            </DialogHeader>
            {gate.confirming ? <DiscardNotice className="mt-3 mb-0" onKeep={gate.keep} onDiscard={gate.discard} /> : null}
          </div>
          <DialogClose asChild>
            <Button type="button" variant="ghost" size="icon" aria-label="Close" className="absolute top-4 right-3">
              <X />
            </Button>
          </DialogClose>
          <div ref={scroller} className="min-h-0 flex-1 overflow-y-auto overscroll-contain px-5 pb-5 max-sm:px-4 max-sm:pb-[max(1.25rem,env(safe-area-inset-bottom))]">
            {children}
          </div>
        </DialogContent>
      ) : null}
    </Dialog>
  );
}
