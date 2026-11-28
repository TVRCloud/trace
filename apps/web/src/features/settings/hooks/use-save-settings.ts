import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { UpdateSettingsInput } from "@trace/shared/settings";
import { toast } from "sonner";
import { saveSettings, settingsQuery } from "@/lib/settings";

/** Saves one preference at once (no Save button), then refreshes everything that counts by it. */
export function useSaveSettings() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (input: UpdateSettingsInput) => saveSettings(input),
    onSuccess: (settings) => {
      queryClient.setQueryData(settingsQuery.queryKey, settings);
      void queryClient.invalidateQueries();
      toast.success("Saved");
    },
    onError: (error) => toast.error(error.message),
  });
}
