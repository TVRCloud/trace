import type { ReactNode } from "react";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";

/** The New entry dialog frame; its content comes from the entry feature via the `_app` route. */
export function NewEntryDialog({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(100%-2rem,32rem)] rounded-xl">
        <DialogHeader>
          <DialogTitle className="text-title2">New entry</DialogTitle>
          <DialogDescription className="text-body-sm text-ink2">An expense, income or transfer.</DialogDescription>
        </DialogHeader>
        {children}
      </DialogContent>
    </Dialog>
  );
}
