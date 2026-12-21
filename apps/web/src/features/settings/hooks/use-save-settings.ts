import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Settings, UpdateSettingsInput } from "@trace/shared/settings";
import { toast } from "sonner";
import { conflictCurrent, describeError, isNetworkError } from "@/lib/api-error";
import { QUEUED_MESSAGE, enqueue, rebaseQueuedSettings } from "@/lib/outbox";
import { saveSettingsFrom, settingsBase, settingsQuery } from "@/lib/settings";
import { settingsConflictText } from "../utils/settings-conflict";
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
    enqueue({ kind: "settings.update", entityId: null, input, base: settingsBase(queryClient), label: "Settings", draft: input });
    queryClient.setQueryData<Settings>(settingsQuery.queryKey, (s) => (s ? { ...s, ...input } : s));
    toast(QUEUED_MESSAGE);
  }

  const mutation = useMutation({
    mutationFn: (input: UpdateSettingsInput) => saveSettingsFrom(queryClient, input),
    meta: { action: "save your settings", inline },
    onSuccess: (settings, input) => {
      queryClient.setQueryData(settingsQuery.queryKey, settings);
      // A settings edit waiting for the connection was made from the old updatedAt: it would 409 against this very edit.
      rebaseQueuedSettings(settings.updatedAt, input);
      const refreshed = Promise.all(settingsRefreshKeys(input).map((key) => queryClient.invalidateQueries({ queryKey: key })));
      if (!inline) toast.success("Saved");
      return refreshed;
    },
    onError: inline
      ? undefined
      : (error, input) => {
          // 401: the sign-in dialog handles it and sends the save again.
          if ((error as { status?: number }).status === 401) return;
          // Changed on another device: the cached settings are already the latest (saveSettingsFrom); say so, and reload what counts by them.
          const latest = conflictCurrent<Settings>(error);
          if (latest) {
            for (const key of settingsRefreshKeys(latest)) void queryClient.invalidateQueries({ queryKey: key });
            toast.message(settingsConflictText(input, latest));
            return;
          }
          toast.error(
            describeError(error, "save your settings"),
            isNetworkError(error) ? { action: { label: "Save when connection is back", onClick: () => queue(input) }, duration: 10_000 } : undefined,
          );
        },
  });
  return Object.assign(mutation, { queue });
}
