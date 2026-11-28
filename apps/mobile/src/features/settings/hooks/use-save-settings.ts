import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { UpdateSettingsInput } from "@trace/shared/settings";
import { saveSettings, settingsQuery } from "@/lib/settings";

/** Saves one preference at once, then refreshes everything that counts by it. */
export function useSaveSettings(onError: (message: string) => void) {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (input: UpdateSettingsInput) => saveSettings(input),
    onSuccess: (settings) => {
      queryClient.setQueryData(settingsQuery.queryKey, settings);
      void queryClient.invalidateQueries();
    },
    onError: (error) => onError(error.message),
  });
}
