import { useQueryClient } from "@tanstack/react-query";
import { useRouter } from "@tanstack/react-router";
import { useState } from "react";
import { toast } from "sonner";
import { authClient } from "@/lib/auth-client";
import { claimDevice } from "@/lib/device-owner";
import { clearAllDrafts } from "@/lib/drafts";
import { clearOutbox } from "@/lib/outbox";
import { type DeleteAccountProblem, deleteAccountProblem } from "../utils/delete-account";

/**
 * Deletes the account for good (issue #43, ADR 0031). The password is checked
 * on the server. On success the cache is cleared the way sign-out does it, so
 * nothing of the account lingers, and the person lands on the home page.
 * Returns the problem to show when it fails; nothing is queued while offline.
 */
export function useDeleteAccount() {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [pending, setPending] = useState(false);

  async function deleteAccount(password: string): Promise<DeleteAccountProblem | undefined> {
    setPending(true);
    try {
      const { error } = await authClient.deleteUser({ password });
      if (error) return deleteAccountProblem(error);
    } catch (error) {
      // fetch rejects when the network is down: the request never reached the server.
      return deleteAccountProblem(error);
    } finally {
      setPending(false);
    }
    // Like sign-out: nothing of the deleted account stays in this browser (cache, waiting saves, drafts).
    queryClient.clear();
    clearOutbox();
    clearAllDrafts();
    claimDevice(null);
    await router.navigate({ to: "/" });
    toast.success("Your account and all its data were deleted.");
    return undefined;
  }

  return { deleteAccount, pending };
}
