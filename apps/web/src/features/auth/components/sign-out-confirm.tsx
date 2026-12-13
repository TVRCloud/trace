import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Spinner } from "@/components/ui/spinner";
import { signOutQuestion } from "../utils/sign-out-waiting";

/** Asked before signing out with saves still waiting: sending them is the first choice, losing them the last. */
export function SignOutConfirm({
  open,
  waiting,
  sending,
  signingOut,
  problem,
  onSendNow,
  onSignOutAnyway,
  onCancel,
}: {
  open: boolean;
  waiting: number;
  sending: boolean;
  signingOut: boolean;
  problem?: string;
  onSendNow: () => void;
  onSignOutAnyway: () => void;
  onCancel: () => void;
}) {
  const busy = sending || signingOut;
  return (
    <Dialog open={open} onOpenChange={(next) => (!next && !busy ? onCancel() : undefined)}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>Saves not sent</DialogTitle>
          <DialogDescription>{signOutQuestion(waiting)}</DialogDescription>
        </DialogHeader>
        {problem ? (
          <p role="alert" className="text-body-sm text-ink2">
            {problem}
          </p>
        ) : null}
        <DialogFooter className="gap-2 sm:flex-row-reverse sm:justify-start">
          <Button onClick={onSendNow} disabled={busy}>
            {sending ? <Spinner /> : null}
            Send now
          </Button>
          <Button variant="destructive" onClick={onSignOutAnyway} disabled={busy}>
            Sign out anyway
          </Button>
          <Button variant="secondary" onClick={onCancel} disabled={busy}>
            Cancel
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
