import { useQuery } from "@tanstack/react-query";
import { CardError } from "@/components/feedback/card-error";
import { Reserved } from "@/components/feedback/reserved";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { useToday } from "@/hooks/use-today";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { planQuery } from "@/lib/money-plan";
import { settingsQuery } from "@/lib/settings";
import { PlanSetupForm } from "./plan-setup-form";

/**
 * The setup sheet in a dialog (a bottom sheet on a phone), opened from Plan, Settings and the breakdown. `focus` starts on the weekly amount. It needs
 * settings, categories and accounts; the plan only adds the 3-month average, so a plan that fails to load never
 * blocks setup. Closing with unsaved edits asks first.
 */
export function PlanSetupDialog({ open, focus, onClose }: { open: boolean; focus?: "weekly"; onClose: () => void }) {
  const gate = useUnsavedGate(open);
  return (
    <DetailDialog open={open} title="Plan your month" description="Tell Trace what you take home, and it works out what's left to spend." onClose={onClose} gate={gate}>
      {open ? <SetupBody focus={focus} onClose={onClose} onDirtyChange={gate.setUnsaved} /> : null}
    </DetailDialog>
  );
}

function SetupBody({ focus, onClose, onDirtyChange }: { focus?: "weekly"; onClose: () => void; onDirtyChange: (dirty: boolean) => void }) {
  const today = useToday();
  const settings = useQuery(settingsQuery);
  const categories = useQuery(categoriesQuery);
  const accounts = useQuery(accountsQuery);
  const plan = useQuery({ ...planQuery(today.slice(0, 7)), retry: false });
  const pending = settings.isPending || categories.isPending || accounts.isPending;
  const loading = useDelayedLoading(pending);
  const failed = [settings, categories, accounts].find((q) => q.isError && !q.data);

  if (failed) {
    return <CardError error={failed.error} what="load your plan's setup" onRetry={() => void failed.refetch()} retrying={failed.isFetching} />;
  }
  if (!settings.data || !categories.data || !accounts.data) {
    return (
      <Reserved visible={loading}>
        <SkeletonRows count={4} label="Loading your plan's setup" />
      </Reserved>
    );
  }
  return (
    <PlanSetupForm
      saved={{ settings: settings.data, categories: categories.data, accounts: accounts.data }}
      average={plan.data?.income.average ?? null}
      onDone={onClose}
      focus={focus}
      onDirtyChange={onDirtyChange}
    />
  );
}
