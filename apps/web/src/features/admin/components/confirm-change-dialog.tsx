import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";

/** Names the consequence before a change that affects every user (design: confirm only for impactful actions). */
export function ConfirmChangeDialog({
  change,
  onConfirm,
  onCancel,
  pending = false,
}: {
  change: { title: string; message: string; action: string } | null;
  onConfirm: () => void;
  onCancel: () => void;
  /** The change is being sent: both buttons wait and the dialog can't be dismissed. */
  pending?: boolean;
}) {
  return (
    <Dialog open={!!change} onOpenChange={(open) => !open && !pending && onCancel()}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>{change?.title}</DialogTitle>
          <DialogDescription>{change?.message}</DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button variant="secondary" onClick={onCancel} disabled={pending}>
            Cancel
          </Button>
          <Button onClick={onConfirm} disabled={pending}>
            {pending ? <Spinner className="size-4" aria-label="Sending" /> : null}
            {change?.action}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
