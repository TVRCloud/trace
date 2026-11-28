import { STEP_UP_MINUTES } from "@trace/shared";
import { ShieldCheck } from "lucide-react";
import { type FormEvent, useId, useState } from "react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { confirmPassword } from "../api/admin-api";

/**
 * "Confirm it's you" before admin changes (ADR 0021). The password goes only
 * to the step-up endpoint, is never stored, and the field is cleared on close.
 */
export function StepUpDialog({ open, onConfirmed, onCancel }: { open: boolean; onConfirmed: () => void; onCancel: () => void }) {
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string>();
  const [busy, setBusy] = useState(false);
  const fieldId = useId();
  const errorId = useId();

  const close = () => {
    setPassword("");
    setError(undefined);
    onCancel();
  };

  async function submit(e: FormEvent) {
    e.preventDefault();
    if (!password) return setError("Enter your password.");
    setBusy(true);
    setError(undefined);
    try {
      await confirmPassword(password);
      setPassword("");
      onConfirmed();
    } catch (err) {
      setPassword("");
      setError(err instanceof Error ? err.message : "Couldn't confirm. Try again.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={(next) => !next && close()}>
      <DialogContent className="sm:max-w-md">
        <form onSubmit={(e) => void submit(e)} className="grid gap-4">
          <DialogHeader>
            <span className="grid size-11 place-items-center rounded-full bg-card2 text-link" aria-hidden="true">
              <ShieldCheck className="size-5" />
            </span>
            <DialogTitle>Confirm it's you</DialogTitle>
            <DialogDescription>
              Admin changes affect every user. Enter your password to make changes for the next {STEP_UP_MINUTES} minutes.
            </DialogDescription>
          </DialogHeader>
          <div className="grid gap-2">
            <label htmlFor={fieldId} className="text-subhead">
              Password
            </label>
            <Input
              id={fieldId}
              type="password"
              autoComplete="current-password"
              autoFocus
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              aria-invalid={!!error}
              aria-describedby={error ? errorId : undefined}
            />
            {error ? (
              <p id={errorId} role="alert" className="text-footnote text-expense">
                {error}
              </p>
            ) : null}
          </div>
          <DialogFooter>
            <Button type="button" variant="secondary" onClick={close}>
              Cancel
            </Button>
            <Button type="submit" disabled={busy}>
              {busy ? "Checking…" : "Confirm"}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
