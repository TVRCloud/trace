import { ErrorCode } from "@trace/shared";
import { useQueryClient } from "@tanstack/react-query";
import { useCallback, useRef, useState } from "react";
import { AdminApiError, adminMeQuery } from "../api/admin-api";

/**
 * Runs an admin change; when the server asks for the password (428), opens
 * the confirm dialog and retries the change once it's confirmed. The dialog
 * is the only place the password goes, and only to the step-up endpoint.
 */
export function useStepUp() {
  const queryClient = useQueryClient();
  const [open, setOpen] = useState(false);
  const pending = useRef<{ retry: () => void; cancel: () => void } | null>(null);

  const run = useCallback(<T,>(action: () => Promise<T>): Promise<T> => {
    return action().catch((error: unknown) => {
      if (!(error instanceof AdminApiError && error.code === ErrorCode.STEP_UP_REQUIRED)) throw error;
      return new Promise<T>((resolve, reject) => {
        pending.current = {
          retry: () => void action().then(resolve, reject),
          cancel: () => reject(error),
        };
        setOpen(true);
      });
    });
  }, []);

  const onConfirmed = useCallback(() => {
    setOpen(false);
    void queryClient.invalidateQueries(adminMeQuery);
    pending.current?.retry();
    pending.current = null;
  }, [queryClient]);

  const onCancel = useCallback(() => {
    setOpen(false);
    pending.current?.cancel();
    pending.current = null;
  }, []);

  return { run, dialog: { open, onConfirmed, onCancel } };
}
