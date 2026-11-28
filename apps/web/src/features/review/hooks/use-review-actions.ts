import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { ResolveCaptureInput } from "@trace/shared/captures";
import { toast } from "sonner";
import { MONEY_KEYS } from "@/lib/transactions";
import { confirmEverything, confirmPayment, discardCapture, resolveCapture } from "../api/review-api";

/** Confirm, confirm all, resolve and discard; each refreshes Review and everything money touches. */
export function useReviewActions() {
  const queryClient = useQueryClient();
  const refresh = () => {
    void queryClient.invalidateQueries({ queryKey: ["review"] });
    for (const key of MONEY_KEYS) void queryClient.invalidateQueries({ queryKey: [...key] });
  };
  const onError = (e: Error) => toast.error(e.message);
  return {
    confirm: useMutation({ mutationFn: ({ id, remember }: { id: string; remember: boolean }) => confirmPayment(id, remember), onSuccess: refresh, onError }),
    confirmAll: useMutation({ mutationFn: confirmEverything, onSuccess: (r) => { refresh(); toast.success(`Confirmed ${r.confirmed}`); }, onError }),
    resolve: useMutation({ mutationFn: ({ id, input }: { id: string; input: ResolveCaptureInput }) => resolveCapture(id, input), onSuccess: refresh, onError }),
    discard: useMutation({ mutationFn: (id: string) => discardCapture(id), onSuccess: refresh, onError }),
  };
}
