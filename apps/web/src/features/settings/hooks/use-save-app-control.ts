import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { AppControlKey } from "@trace/shared";
import { toast } from "sonner";
import { type AdminConfig, adminConfigQuery, saveAppControl } from "../api/admin-config";

/**
 * Changes one app control optimistically: the switch moves at once, rolls
 * back with a toast if saving fails, and confirms with a toast when saved.
 */
export function useSaveAppControl() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: ({ key, value }: { key: AppControlKey; value: unknown; label: string }) => saveAppControl(key, value),
    onMutate: async ({ key, value }) => {
      await queryClient.cancelQueries(adminConfigQuery);
      const previous = queryClient.getQueryData<AdminConfig | null>(adminConfigQuery.queryKey);
      if (previous) {
        const next: AdminConfig = { ...previous, config: { ...previous.config, [key]: value } as AdminConfig["config"] };
        queryClient.setQueryData(adminConfigQuery.queryKey, next);
      }
      return { previous };
    },
    onError: (error, _vars, context) => {
      if (context?.previous) queryClient.setQueryData(adminConfigQuery.queryKey, context.previous);
      toast.error(error instanceof Error ? error.message : "Couldn't save. Try again.");
    },
    onSuccess: (_data, { label }) => {
      toast.success(`${label} saved. Apps pick it up within a minute.`);
    },
    onSettled: () => queryClient.invalidateQueries(adminConfigQuery),
  });
}
