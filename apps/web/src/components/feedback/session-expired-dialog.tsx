import { useQueryClient } from "@tanstack/react-query";
import { useRouter } from "@tanstack/react-router";
import { type FormEvent, useState } from "react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { ApiError } from "@/lib/api-error";
import { authClient } from "@/lib/auth-client";
import { abandonSignIn, signedInAgain } from "@/lib/session-expired";
import { InlineMessage } from "./inline-message";

/**
 * Signed out mid-use (states.md section 8): sign in again in place, then the
 * request that failed is sent again and the dialog closes, so the person stays
 * on the same screen with what they typed. Only the same account can sign in
 * here: a different one would receive this one's unsaved changes.
 * Loaded on demand (it brings the auth client).
 */
export function SessionExpiredDialog({ email }: { email: string | null }) {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string>();
  const [pending, setPending] = useState(false);

  function leave() {
    // Drafts keep open forms (use-form-draft), so going to the sign-in page loses nothing typed.
    abandonSignIn(new ApiError({ status: 401, code: "UNAUTHORIZED", message: "Signed out." }));
    queryClient.setQueryData(["session"], null);
    void router.navigate({ to: "/sign-in", search: { redirect: window.location.pathname + window.location.search } });
  }

  async function submit(e: FormEvent) {
    e.preventDefault();
    if (!email || pending) return;
    if (!password) return setError("Enter your password");
    setPending(true);
    setError(undefined);
    try {
      const { error: failed } = await authClient.signIn.email({ email, password });
      if (failed) {
        setPassword("");
        setError(failed.message ?? "That password didn't work. Try again.");
        return;
      }
      void queryClient.invalidateQueries({ queryKey: ["session"] });
      setPassword("");
      signedInAgain();
    } catch {
      setError("Couldn't reach Trace. Check your connection and try again.");
    } finally {
      setPending(false);
    }
  }

  return (
    // Not dismissible by Escape or a click outside: the waiting save needs an answer.
    <Dialog open onOpenChange={() => undefined}>
      <DialogContent showCloseButton={false} className="sm:max-w-md" onEscapeKeyDown={(e) => e.preventDefault()} onPointerDownOutside={(e) => e.preventDefault()}>
        <form onSubmit={submit} className="flex flex-col gap-4">
          <DialogHeader>
            <DialogTitle className="text-title3">You've been signed out</DialogTitle>
            <DialogDescription className="text-body-sm text-ink2">Sign in to continue. Your changes are kept.</DialogDescription>
          </DialogHeader>
          {email ? (
            <>
              <p className="text-body-sm text-ink2">
                Signed in as <span className="text-ink">{email}</span>
              </p>
              <div>
                <label htmlFor="reauth-password" className="text-subhead">
                  Password
                </label>
                <Input
                  id="reauth-password"
                  type="password"
                  autoComplete="current-password"
                  autoFocus
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  aria-invalid={!!error}
                  aria-describedby={error ? "reauth-error" : undefined}
                  className="mt-1"
                />
              </div>
              <div id="reauth-error">
                <InlineMessage warn message={error} />
              </div>
            </>
          ) : null}
          <DialogFooter>
            <Button type="button" variant="secondary" onClick={leave} disabled={pending}>
              Go to sign in
            </Button>
            {email ? (
              <Button type="submit" disabled={pending}>
                {pending ? <Spinner /> : null}
                Sign in
              </Button>
            ) : null}
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
