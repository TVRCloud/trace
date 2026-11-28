import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { ResolveCaptureInput } from "@trace/shared/captures";
import { Haptics } from "@/lib/haptics";
import { snackbar } from "@/lib/snackbar";
import { MONEY_KEYS } from "@/lib/transactions";
import { confirmEverything, confirmPayment, discardCapture, resolveCapture } from "../api/review-api";

/** Confirm, confirm all, resolve and discard; each refreshes Review and everything money touches. */
export function useReviewActions() {
  const queryClient = useQueryClient();
  const refresh = () => {
    void queryClient.invalidateQueries({ queryKey: ["review"] });
    for (const key of MONEY_KEYS) void queryClient.invalidateQueries({ queryKey: [...key] });
  };
  const onError = (e: Error) => snackbar.show(e.message);
  return {
    confirm: useMutation({ mutationFn: ({ id, remember }: { id: string; remember: boolean }) => confirmPayment(id, remember), onSuccess: () => { Haptics.success(); refresh(); }, onError }),
    confirmAll: useMutation({ mutationFn: confirmEverything, onSuccess: (r) => { Haptics.success(); refresh(); snackbar.show(`Confirmed ${r.confirmed}`); }, onError }),
    resolve: useMutation({ mutationFn: ({ id, input }: { id: string; input: ResolveCaptureInput }) => resolveCapture(id, input), onSuccess: () => { Haptics.success(); refresh(); }, onError }),
    discard: useMutation({ mutationFn: (id: string) => discardCapture(id), onSuccess: refresh, onError }),
  };
}
