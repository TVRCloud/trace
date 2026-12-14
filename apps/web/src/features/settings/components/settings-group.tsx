import type { ReactNode } from "react";
import { cn } from "@/lib/utils";
import { PANEL } from "../utils/settings-styles";

/** A titled panel; the title is focusable so the section list can move focus to it. */
export function SettingsGroup({ id, title, children, className }: { id: string; title: string; children: ReactNode; className?: string }) {
  return (
    <section aria-labelledby={id} className={cn(PANEL, "flex flex-col", className)}>
      <h2 id={id} tabIndex={-1} className="scroll-mt-6 px-5 pt-5 pb-3 text-headline outline-none">
        {title}
      </h2>
      {children}
    </section>
  );
}
