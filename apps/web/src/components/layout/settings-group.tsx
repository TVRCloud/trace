import type { ReactNode } from "react";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { cn } from "@/lib/utils";

/** A titled panel (a `Card` with no padding: its rows run edge to edge); the title is focusable so the section list can move focus to it. `count` sits after the title (a saving spinner, say). */
export function SettingsGroup({ id, title, count, children, className }: { id: string; title: string; count?: ReactNode; children: ReactNode; className?: string }) {
  return (
    <Card padding="none" aria-labelledby={id} className={cn("flex flex-col", className)}>
      <div className="px-5 pt-5 pb-3">
        <CardHeader id={id} title={title} count={count} focusable />
      </div>
      {children}
    </Card>
  );
}
