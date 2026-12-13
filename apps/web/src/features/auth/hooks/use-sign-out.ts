import { useQueryClient } from "@tanstack/react-query";
import { useRouter } from "@tanstack/react-router";
import { useState } from "react";
import { toast } from "sonner";
import { authClient } from "@/lib/auth-client";
import { claimDevice } from "@/lib/device-owner";
import { clearAllDrafts } from "@/lib/drafts";
import { clearOutbox, flushOutbox, getOutbox, useOutbox } from "@/lib/outbox";
import { stillWaitingText } from "../utils/sign-out-waiting";

/**
 * Signs out, clears every cached query, waiting save and draft (so no data of
 * this account lingers in the browser, and the key that encrypted it is
 * deleted), and goes home. The button never stays stuck: a thrown error
 * (offline) ends the pending state too.
 *
 * Saves still waiting are never dropped without asking: `signOut` opens the
 * confirmation first (`confirming`), and `sendNow` tries to send them before
 * signing out.
 */
export function useSignOut() {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [pending, setPending] = useState(false);
  const [confirming, setConfirming] = useState(false);
  const [sending, setSending] = useState(false);
  const [leftOver, setLeftOver] = useState<string>();
  const waiting = useOutbox().length;

  async function signOutNow() {
    setPending(true);
    try {
      const { error } = await authClient.signOut();
      if (error) {
        toast.error(error.message ?? "Couldn't sign out. Try again.");
        return;
      }
      setConfirming(false);
      queryClient.clear();
      clearOutbox();
      clearAllDrafts();
      // Forgets who this browser's stored data belonged to and deletes the encryption key.
      claimDevice(null);
      await router.navigate({ to: "/" });
    } catch {
      toast.error("Couldn't reach Trace to sign out. Check your connection and try again.");
    } finally {
      setPending(false);
    }
  }

  function signOut() {
    setLeftOver(undefined);
    if (waiting > 0) setConfirming(true);
    else void signOutNow();
  }

  async function sendNow() {
    setSending(true);
    setLeftOver(undefined);
    try {
      await flushOutbox();
    } finally {
      setSending(false);
    }
    const remaining = getOutbox().length;
    if (remaining === 0) await signOutNow();
    else setLeftOver(stillWaitingText(remaining));
  }

  return {
    signOut,
    pending,
    waiting,
    confirming,
    sending,
    leftOver,
    signOutAnyway: signOutNow,
    sendNow,
    cancel: () => setConfirming(false),
  };
}
