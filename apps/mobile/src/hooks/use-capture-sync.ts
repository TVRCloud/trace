import { useQueryClient } from "@tanstack/react-query";
import { useEffect } from "react";
import { AppState } from "react-native";
import { capture } from "trace-capture";
import { syncCaptures } from "@/lib/capture-sync";
import { MONEY_KEYS } from "@/lib/transactions";

/**
 * Sends caught bank messages when the app opens and each time it comes back
 * to the front (the background task may not always get to run). Refreshes
 * Review and the money screens when something arrived.
 */
export function useCaptureSync() {
  const queryClient = useQueryClient();
  useEffect(() => {
    if (!capture) return;
    const run = () =>
      void syncCaptures().then((s) => {
        if (!s.sent) return;
        void queryClient.invalidateQueries({ queryKey: ["review"] });
        for (const key of MONEY_KEYS) void queryClient.invalidateQueries({ queryKey: [...key] });
      });
    run();
    const sub = AppState.addEventListener("change", (state) => state === "active" && run());
    return () => sub.remove();
  }, [queryClient]);
}
