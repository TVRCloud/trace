import { createFileRoute } from "@tanstack/react-router";
import { Sparkles } from "lucide-react";

// Placeholder until the Phase 1 dashboard (docs/features.md).
export const Route = createFileRoute("/_app/app")({
  head: () => ({ meta: [{ title: "Overview · Trace" }] }),
  component: Overview,
});

function Overview() {
  const { session } = Route.useRouteContext();
  const firstName = session.user.name.split(" ")[0] || "there";
  return (
    <main className="mx-auto max-w-[1040px] px-4 py-10 sm:px-6">
      <h1 className="text-[34px] leading-[1.08] font-bold tracking-[-0.025em]">Hi, {firstName}</h1>
      <p className="mt-2 text-[17px] text-ink2">You're signed in as {session.user.email}.</p>
      <section className="mt-8 flex items-start gap-4 rounded-xl bg-card p-6 ring-1 ring-line2">
        <span className="grid size-11 shrink-0 place-items-center rounded-full bg-card2 text-link" aria-hidden="true">
          <Sparkles className="size-5" />
        </span>
        <div>
          <h2 className="text-[20px] font-semibold tracking-[-0.015em]">Your overview is on its way</h2>
          <p className="mt-1 text-[15px] text-ink2">
            Accounts, transactions and budgets arrive next. Your account is ready for them.
          </p>
        </div>
      </section>
    </main>
  );
}
