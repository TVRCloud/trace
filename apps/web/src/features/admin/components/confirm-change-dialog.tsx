import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";

/** Names the consequence before a change that affects every user (design: confirm only for impactful actions). */
export function ConfirmChangeDialog({
  change,
  onConfirm,
  onCancel,
}: {
  change: { title: string; message: string; action: string } | null;
  onConfirm: () => void;
  onCancel: () => void;
}) {
  return (
    <Dialog open={!!change} onOpenChange={(open) => !open && onCancel()}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>{change?.title}</DialogTitle>
          <DialogDescription>{change?.message}</DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button variant="secondary" onClick={onCancel}>
            Cancel
          </Button>
          <Button onClick={onConfirm}>{change?.action}</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
