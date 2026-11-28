import { Link } from "@tanstack/react-router";
import { ChartPie, ChevronRight } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { TOOL_ITEMS } from "@/components/navigation/nav-items";

/** Overview (placeholder until the Phase 1 dashboard): greeting, doors into Review and Plan, and what's coming. */
export function OverviewPage() {
  const { user } = useShell();
  const firstName = user.name.split(" ")[0] || "there";
  return (
    <>
      <PageHeader title="Overview" subtitle={`Hi, ${firstName}. Here's where your money stands.`} />
      <div className="grid gap-4 md:grid-cols-2">
        {TOOL_ITEMS.map((item) => (
          <Link
            key={item.to}
            to={item.to}
            className="group flex items-center gap-4 rounded-xl bg-card p-5 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
          >
            <span className="grid size-11 shrink-0 place-items-center rounded-full bg-card2 text-link group-hover:bg-card" aria-hidden="true">
              <item.icon className="size-5" />
            </span>
            <span className="min-w-0 flex-1">
              <span className="block text-headline">{item.label}</span>
              <span className="block text-footnote text-ink2">{item.description}</span>
            </span>
            <ChevronRight className="size-5 text-ink3" aria-hidden="true" />
          </Link>
        ))}
      </div>
      <div className="mt-4">
        <EmptyState icon={ChartPie} title="Nothing to show yet" body="Add an account and your first transactions, and your overview fills in." />
      </div>
    </>
  );
}
