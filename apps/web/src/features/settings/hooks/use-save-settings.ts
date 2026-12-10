import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Settings, UpdateSettingsInput } from "@trace/shared/settings";
import { toast } from "sonner";
import { describeError, isNetworkError } from "@/lib/api-error";
import { QUEUED_MESSAGE, enqueue } from "@/lib/outbox";
import { saveSettings, settingsQuery } from "@/lib/settings";
import { settingsRefreshKeys } from "../utils/settings-refresh";

/**
 * Saves settings, then refreshes only what counts by the change. `inline`:
 * the form shows failures itself (SaveProblem), so no toast; otherwise a
 * failure toasts, and a lost connection offers "Save when connection is back"
 * (issue #56). `queue` puts a save on the waiting list and shows it at once.
 */
export function useSaveSettings({ inline = false }: { inline?: boolean } = {}) {
  const queryClient = useQueryClient();

  function queue(input: UpdateSettingsInput) {
    enqueue({ kind: "settings.update", entityId: null, input, label: "Settings", draft: input });
    queryClient.setQueryData<Settings>(settingsQuery.queryKey, (s) => (s ? { ...s, ...input } : s));
    toast(QUEUED_MESSAGE);
  }

  const mutation = useMutation({
    mutationFn: (input: UpdateSettingsInput) => saveSettings(input),
    meta: { action: "save your settings", inline },
    onSuccess: (settings, input) => {
      queryClient.setQueryData(settingsQuery.queryKey, settings);
      for (const key of settingsRefreshKeys(input)) void queryClient.invalidateQueries({ queryKey: key });
      if (!inline) toast.success("Saved");
    },
    onError: inline
      ? undefined
      : (error, input) => {
          // 401: the sign-in dialog handles it and sends the save again.
          if ((error as { status?: number }).status === 401) return;
          toast.error(
            describeError(error, "save your settings"),
            isNetworkError(error) ? { action: { label: "Save when connection is back", onClick: () => queue(input) }, duration: 10_000 } : undefined,
          );
        },
  });
  return Object.assign(mutation, { queue });
}
