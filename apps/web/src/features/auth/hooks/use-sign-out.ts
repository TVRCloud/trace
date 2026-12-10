import { useQueryClient } from "@tanstack/react-query";
import { useRouter } from "@tanstack/react-router";
import { useState } from "react";
import { toast } from "sonner";
import { authClient } from "@/lib/auth-client";
import { clearAllDrafts } from "@/lib/drafts";
import { clearOutbox } from "@/lib/outbox";

/**
 * Signs out, clears every cached query, waiting save and draft (so no data of
 * this account lingers in the browser), and goes home. The button never stays
 * stuck: a thrown error (offline) ends the pending state too.
 */
export function useSignOut() {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [pending, setPending] = useState(false);

  async function signOut() {
    setPending(true);
    try {
      const { error } = await authClient.signOut();
      if (error) {
        toast.error(error.message ?? "Couldn't sign out. Try again.");
        return;
      }
      queryClient.clear();
      clearOutbox();
      clearAllDrafts();
      await router.navigate({ to: "/" });
    } catch {
      toast.error("Couldn't reach Trace to sign out. Check your connection and try again.");
    } finally {
      setPending(false);
    }
  }

  return { signOut, pending };
}
