import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/feedback/inline-message";
import { useCanWrite } from "@/hooks/use-can-write";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";

/** `online`: the action can't wait for the connection (a delete), so it is disabled offline with the reason. */
export type Confirm = { title: string; body: string; action: string; onConfirm: () => void; online?: boolean } | null;

/** Asks before an action that's hard to undo (archive from the form, delete). */
export function ConfirmDialog({ confirm, onClose }: { confirm: Confirm; onClose: () => void }) {
  const { canWrite, reason } = useCanWrite(confirm?.action.toLowerCase() ?? "make this change");
  const blocked = !!confirm?.online && !canWrite;
  return (
    <Dialog open={!!confirm} onOpenChange={(open) => (open ? null : onClose())}>
      {confirm ? (
        <DialogContent className="gap-4 p-6 sm:max-w-md">
          <DialogHeader>
            <DialogTitle className="text-title3">{confirm.title}</DialogTitle>
            <DialogDescription className="text-body-sm text-ink2">{confirm.body}</DialogDescription>
          </DialogHeader>
          <InlineMessage warn message={blocked ? reason : undefined} />
          <DialogFooter className="mx-0 mb-0 border-0 bg-transparent p-0">
            <Button variant="secondary" onClick={onClose}>
              Cancel
            </Button>
            <Button
              variant="destructive"
              disabled={blocked}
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
