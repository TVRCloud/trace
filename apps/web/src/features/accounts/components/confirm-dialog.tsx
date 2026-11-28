import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";

export type Confirm = { title: string; body: string; action: string; onConfirm: () => void } | null;

/** Asks before an action that's hard to undo (archive from the form, delete). */
export function ConfirmDialog({ confirm, onClose }: { confirm: Confirm; onClose: () => void }) {
  return (
    <Dialog open={!!confirm} onOpenChange={(open) => (open ? null : onClose())}>
      {confirm ? (
        <DialogContent className="gap-4 p-6 sm:max-w-md">
          <DialogHeader>
            <DialogTitle className="text-title3">{confirm.title}</DialogTitle>
            <DialogDescription className="text-body-sm text-ink2">{confirm.body}</DialogDescription>
          </DialogHeader>
          <DialogFooter className="mx-0 mb-0 border-0 bg-transparent p-0">
            <Button variant="secondary" onClick={onClose}>
              Cancel
            </Button>
            <Button
              variant="destructive"
              onClick={() => {
                confirm.onConfirm();
                onClose();
              }}
            >
              {confirm.action}
            </Button>
          </DialogFooter>
        </DialogContent>
      ) : null}
    </Dialog>
  );
}
