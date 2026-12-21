import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { ResolveCaptureInput } from "@trace/shared/captures";
import { toast } from "sonner";
import { describeError, isConflict } from "@/lib/api-error";
import { isReachable } from "@/lib/connection";
import { refreshMoney } from "@/lib/transactions";
import { confirmEverything, confirmPayment, discardCapture, resolveCapture, unconfirmPayment } from "../api/review-api";

/**
 * Confirm, confirm all, resolve and discard; each refreshes Review and what
 * money touches (only the first page of loaded lists). Failures say so in a
 * toast, except resolve, whose row shows its own error (meta.inline).
 */
export function useReviewActions() {
  const queryClient = useQueryClient();
  // refreshMoney covers ["review"] too; returned so the button stays pending until the fresh data lands.
  const refresh = () => refreshMoney(queryClient);
  const fail = (action: string) => (e: Error) => toast.error(describeError(e, action));
  const unconfirm = useMutation({ mutationFn: (id: string) => unconfirmPayment(id), onSuccess: refresh, onError: fail("undo the confirm") });
  return {
    unconfirm,
    // Confirmed on the server at once; Undo puts it back in Review there (a remembered category rule stays).
    confirm: useMutation({
      mutationFn: ({ id, remember }: { id: string; remember: boolean }) => confirmPayment(id, remember),
      onSuccess: (_data, { id }) => {
        toast("Confirmed", {
          action: {
            label: "Undo",
            // Undo is never queued: offline, say why it waits instead of failing with a network error.
            onClick: () => (isReachable() ? unconfirm.mutate(id) : toast.error("Connect to the internet to undo it.")),
          },
        });
        return refresh();
      },
      onError: fail("confirm the payment"),
    }),
    confirmAll: useMutation({
      mutationFn: confirmEverything,
      onSuccess: (r) => {
        toast.success(`Confirmed ${r.confirmed} ${r.confirmed === 1 ? "payment" : "payments"}`);
        return refresh();
      },
      onError: fail("confirm the payments"),
    }),
    resolve: useMutation({ mutationFn: ({ id, input }: { id: string; input: ResolveCaptureInput }) => resolveCapture(id, input), onSuccess: refresh,
      onError: (e) => {
        // 409: the message was already linked to a different transfer. Reload Review to show where it stands.
        if (!isConflict(e)) return;
        toast.message("This one already moved on. Showing the latest.");
        return refresh();
      },
      meta: { inline: true },
    }),
    discard: useMutation({ mutationFn: (id: string) => discardCapture(id), onSuccess: refresh, onError: fail("discard the message") }),
  };
}
