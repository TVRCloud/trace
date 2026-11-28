import type { ReactNode } from "react";

/** Title and subtitle at the top of the sign-in and sign-up pages. */
export function AuthHeading({ title, subtitle }: { title: string; subtitle: ReactNode }) {
  return (
    <div className="mb-8">
      <h1 className="text-large-title">{title}</h1>
      <p className="mt-2 text-body text-ink2">{subtitle}</p>
    </div>
  );
}
