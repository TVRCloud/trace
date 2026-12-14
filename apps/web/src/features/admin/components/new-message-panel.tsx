import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle } from "@/components/ui/sheet";
import { MessagePanelBody } from "./message-panel-body";

/**
 * The New message panel: a sheet from the right on wide windows, the whole screen on a phone. The form is on the left;
 * on the right "What will happen" (asked of the server for this exact send), and the Send button. Sending
 * to everyone asks to confirm first; to chosen people it just goes. The panel's state resets each time it opens.
 */
export function NewMessagePanel({ open, onOpenChange, preselect, onSent }: { open: boolean; onOpenChange: (open: boolean) => void; preselect?: string | undefined; onSent: (id: string) => void }) {
  return (
    <Sheet open={open} onOpenChange={onOpenChange}>
      <SheetContent side="right" className="gap-0 overflow-y-auto p-0 data-[side=right]:w-full data-[side=right]:sm:max-w-5xl">
        <SheetHeader className="border-b border-line2 p-5 pr-16">
          <SheetTitle className="text-title3">New message</SheetTitle>
          <SheetDescription className="text-footnote text-ink2">Goes to people's inbox and, for those with a phone set up, as a push notification.</SheetDescription>
        </SheetHeader>
        <MessagePanelBody preselect={preselect} onSent={onSent} />
      </SheetContent>
    </Sheet>
  );
}
