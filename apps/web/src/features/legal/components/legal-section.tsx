import type { ReactNode } from "react";

/** One headed block of a legal page: an h2 and its paragraphs or lists. */
export function LegalSection({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="mt-10 first:mt-0">
      <h2 className="text-title2 text-ink">{title}</h2>
      <div className="mt-3 space-y-3 text-body text-ink2 [&_li]:mt-1.5 [&_ul]:list-disc [&_ul]:space-y-1 [&_ul]:pl-5">{children}</div>
    </section>
  );
}
