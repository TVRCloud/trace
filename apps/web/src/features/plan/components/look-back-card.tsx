import { CalendarDays, ChartLine, ChevronRight } from "lucide-react";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { ListRow } from "@/components/layout/list-row";
import { RowIcon } from "@/components/layout/row-icon";

const ROWS = [
  { to: "/weekly-review", icon: CalendarDays, title: "Weekly recap", text: "How last week went" },
  { to: "/plan/trends", icon: ChartLine, title: "Trends", text: "How your months compare" },
] as const;

/** Plan's doors to the past: the Weekly recap and Trends. */
export function LookBackCard({ className }: { className?: string }) {
  return (
    <Card aria-labelledby="plan-look-back" className={className}>
      <CardHeader id="plan-look-back" title="Look back" />
      <ul className="-mx-3 flex flex-col">
        {ROWS.map((r) => (
          <li key={r.to}>
            <ListRow to={r.to} leading={<RowIcon icon={r.icon} />} title={r.title} subtitle={r.text} meta={<ChevronRight className="size-5 text-ink3" aria-hidden="true" />} />
          </li>
        ))}
      </ul>
    </Card>
  );
}
