import { ListChecks } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PageHeader } from "@/components/layout/page-header";

/** Review (placeholder until the feature arrives). */
export function ReviewPage() {
  return (
    <>
      <PageHeader title="Review" />
      <EmptyState icon={ListChecks} title="All caught up" body="Anything Trace isn't sure about waits here for one tap to confirm." />
    </>
  );
}
