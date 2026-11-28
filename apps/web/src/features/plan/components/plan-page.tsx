import { Target } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PageHeader } from "@/components/layout/page-header";

/** Plan (placeholder until the feature arrives). */
export function PlanPage() {
  return (
    <>
      <PageHeader title="Plan" />
      <EmptyState icon={Target} title="Plans come next" body="Budgets, spend limits, goals and bills will live here." />
    </>
  );
}
