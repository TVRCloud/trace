import { useMutation, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { PLAN_KEYS, setBuckets, setCountsAsSavings } from "@/lib/money-plan";
import { saveSettingsFrom, settingsQuery } from "@/lib/settings";
import type { SetupWrites } from "@/utils/plan-setup";

/**
 * Saves the setup sheet: categories' buckets in one batch, then each savings account switch, then take-home pay
 * and split. Settings go last, so a plan never runs on new percents with old buckets. Every write is idempotent
 * (same values again), so Retry after a partial failure is safe.
 */
export function usePlanSetupSave({ first, onSaved }: { first: boolean; onSaved: () => void }) {
  const queryClient = useQueryClient();
  const mutation = useMutation({
    mutationFn: async (writes: SetupWrites) => {
      if (writes.buckets) await setBuckets(writes.buckets);
      await Promise.all(writes.accounts.map((a) => setCountsAsSavings(a.id, a.countsAsSavings, a.base)));
      if (writes.settings) {
        const settings = await saveSettingsFrom(queryClient, writes.settings);
        queryClient.setQueryData(settingsQuery.queryKey, settings);
      }
    },
    meta: { action: "save your plan", inline: true },
    onSettled: () => {
      for (const key of [...PLAN_KEYS, ["budgets"]]) void queryClient.invalidateQueries({ queryKey: [...key] });
    },
    onSuccess: () => {
      toast.success(first ? "Plan started" : "Plan saved");
      onSaved();
    },
  });
  return mutation;
}
