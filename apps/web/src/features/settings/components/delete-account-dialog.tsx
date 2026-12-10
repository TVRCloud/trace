import { type FormEvent, useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { useOnline } from "@/hooks/use-online";
import { useDeleteAccount } from "../hooks/use-delete-account";
import { DELETE_CONFIRM_WORD, type DeleteAccountProblem, canDeleteAccount } from "../utils/delete-account";

const GONE = ["All your accounts and cards", "Every transaction", "Budgets and spend limits", "Recurring bills", "Payments captured from your phone", "Categories and settings"];

/** Confirms the irreversible delete: names what goes, asks the password again and the word DELETE (design: name the consequence). */
export function DeleteAccountDialog({ open, onOpenChange }: { open: boolean; onOpenChange: (open: boolean) => void }) {
  const { deleteAccount, pending } = useDeleteAccount();
  const online = useOnline();
  const [password, setPassword] = useState("");
  const [typed, setTyped] = useState("");
  const [problem, setProblem] = useState<DeleteAccountProblem>();

  const close = (next: boolean) => {
    if (pending) return;
    if (!next) {
      setPassword("");
      setTyped("");
      setProblem(undefined);
    }
    onOpenChange(next);
  };

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (!canDeleteAccount(password, typed) || pending) return;
    setProblem(undefined);
    const failed = await deleteAccount(password);
    if (failed) {
      setProblem(failed);
      if (failed.field === "password") setPassword("");
    }
  };

  return (
    <Dialog open={open} onOpenChange={close}>
      <DialogContent className="sm:max-w-md">
        <form onSubmit={submit} className="flex flex-col gap-4">
          <DialogHeader>
            <DialogTitle>Delete your account?</DialogTitle>
            <DialogDescription>This deletes, permanently and at once:</DialogDescription>
          </DialogHeader>
          <ul className="list-disc space-y-0.5 pl-5 text-body-sm text-ink">
            {GONE.map((item) => (
              <li key={item}>{item}</li>
            ))}
          </ul>
          <p className="text-body-sm font-semibold text-ink">This can't be undone. There is no way to get it back.</p>
          <div>
            <label htmlFor="delete-password" className="text-subhead">
              Your password
            </label>
            <Input
              id="delete-password"
              type="password"
              autoComplete="current-password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              aria-invalid={problem?.field === "password"}
              aria-describedby={problem?.field === "password" ? "delete-password-error" : undefined}
              className="mt-1"
            />
            {problem?.field === "password" ? (
              <p id="delete-password-error" role="alert" className="mt-1 text-footnote text-destructive">
                {problem.message}
              </p>
            ) : null}
          </div>
          <div>
            <label htmlFor="delete-confirm" className="text-subhead">
              Type {DELETE_CONFIRM_WORD} to confirm
            </label>
            <Input id="delete-confirm" autoComplete="off" autoCapitalize="characters" spellCheck={false} value={typed} onChange={(e) => setTyped(e.target.value)} className="mt-1" />
          </div>
          <InlineMessage warn message={problem?.field ? undefined : problem?.message} />
          <InlineMessage warn message={online ? undefined : "You're offline. Connect to the internet to delete your account."} />
          <DialogFooter>
            <Button type="button" variant="secondary" onClick={() => close(false)} disabled={pending}>
              Cancel
            </Button>
            <Button type="submit" variant="destructive" disabled={!canDeleteAccount(password, typed) || pending || !online}>
              {pending ? (
                <>
                  <Spinner /> Deleting…
                </>
              ) : (
                "Delete my account"
              )}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
