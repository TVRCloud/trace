import type { ReactNode } from "react";

/** A row of stat tiles that fits the width: as many as fit at 12rem each, then wraps. */
export function StatStrip({ children }: { children: ReactNode }) {
  return <div className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,12rem),1fr))] gap-4.5">{children}</div>;
}
