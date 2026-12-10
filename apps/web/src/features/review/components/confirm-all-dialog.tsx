import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Spinner } from "@/components/ui/spinner";

/**
 * Asks before confirming every payment in Review at once: a bulk action with
 * no undo (states.md section 10), so the button names the consequence.
 */
export function ConfirmAllDialog({
  open,
  count,
  pending,
  onConfirm,
  onOpenChange,
}: {
  open: boolean;
  count: number;
  pending: boolean;
  onConfirm: () => void;
  onOpenChange: (open: boolean) => void;
}) {
  const what = `${count} ${count === 1 ? "payment" : "payments"}`;
  return (
    <Dialog open={open} onOpenChange={(next) => (pending ? undefined : onOpenChange(next))}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle className="text-title3">Confirm {what}?</DialogTitle>
          <DialogDescription className="text-body-sm text-ink2">
            Each one is kept with the category it has now and leaves Review. This can't be undone in one step; you can still edit or delete each payment later.
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button type="button" variant="secondary" onClick={() => onOpenChange(false)} disabled={pending}>
            Cancel
          </Button>
          <Button type="button" onClick={onConfirm} disabled={pending}>
            {pending ? <Spinner /> : null}
            Confirm {what}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
