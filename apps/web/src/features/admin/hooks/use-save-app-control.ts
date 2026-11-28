import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { AppControlKey } from "@trace/shared";
import { toast } from "sonner";
import { type AdminConfig, adminConfigQuery, saveAppControl } from "../api/admin-api";

/**
 * Changes one app control: optimistic (the choice moves at once), sent with
 * the version last seen so a concurrent change is a conflict, not an
 * overwrite.
 */
export function useSaveAppControl() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: ({ key, value, expectedUpdatedAt }: { key: AppControlKey; value: unknown; expectedUpdatedAt: number | null; label: string }) =>
      saveAppControl(key, value, expectedUpdatedAt),
    onMutate: async ({ key, value }) => {
      await queryClient.cancelQueries(adminConfigQuery);
      const previous = queryClient.getQueryData<AdminConfig>(adminConfigQuery.queryKey);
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
    onSuccess: (_data, { label }) => toast.success(`${label} saved. Apps pick it up within a minute.`),
    onSettled: () => {
      void queryClient.invalidateQueries(adminConfigQuery);
      void queryClient.invalidateQueries({ queryKey: ["admin", "audit"] });
    },
  });
}
