import { useCallback, useEffect, useState } from "react";
import { AppState } from "react-native";
import { type BankApp, type CaptureStatus, capture } from "trace-capture";

/** The capture module's status and bank apps, re-read whenever the app returns from a settings screen. */
export function useCaptureStatus() {
  const read = useCallback(() => (capture ? { status: capture.status(), apps: capture.bankApps() } : null), []);
  const [state, setState] = useState<{ status: CaptureStatus; apps: BankApp[] } | null>(read);
  const refresh = useCallback(() => setState(read()), [read]);
  useEffect(() => {
    const sub = AppState.addEventListener("change", (s) => s === "active" && refresh());
    return () => sub.remove();
  }, [refresh]);
  return { state, refresh };
}
