import { useQueryClient } from "@tanstack/react-query";
import { useRouter } from "@tanstack/react-router";
import { useState } from "react";
import { toast } from "sonner";
import { authClient } from "@/lib/auth-client";

/** Signs out, clears every cached query (so no data of this account lingers), and goes home. */
export function useSignOut() {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [pending, setPending] = useState(false);

  async function signOut() {
    setPending(true);
    const { error } = await authClient.signOut();
    if (error) {
      setPending(false);
      toast.error(error.message ?? "Couldn't sign out. Try again.");
      return;
    }
    queryClient.clear();
    await router.navigate({ to: "/" });
  }

  return { signOut, pending };
}
