import { Link } from "@tanstack/react-router";
import { Ban, Lock, MessageSquareText, Server, Smartphone, Trash2 } from "lucide-react";
import type { ReactNode } from "react";

function Fact({ icon, children }: { icon: ReactNode; children: ReactNode }) {
  return (
    <li className="flex items-start gap-3">
      <span className="mt-0.5 grid size-8 shrink-0 place-items-center rounded-full bg-card2 text-ink" aria-hidden="true">
        {icon}
      </span>
      <span className="text-callout text-ink">{children}</span>
    </li>
  );
}

/** What is read, what is sent, and the promises, drawn as phone on one side and Trace's servers on the other. */
export function PrivacySection() {
  return (
    <section id="privacy" className="page scroll-mt-4 pb-[clamp(4rem,9vw,9rem)]" aria-labelledby="privacy-title">
      <div className="grid grid-cols-1 gap-[clamp(2rem,5vw,5rem)] lg:grid-cols-[minmax(0,5fr)_minmax(0,6fr)]">
        <div>
          <h2 id="privacy-title" className="max-w-[16ch] text-section">
            Your messages stay on your phone.
          </h2>
          <p className="mt-5 max-w-[46ch] text-body text-ink2">
            Trace reads bank alerts on the device and sends only what it needs to build your ledger. Nothing is sold, and there are no ads.
          </p>
          <Link to="/privacy" className="mt-6 inline-block rounded-sm text-subhead font-semibold text-link underline underline-offset-4 outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
            Read the privacy policy
          </Link>
        </div>
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
          <div className="rounded-xl bg-card p-6 ring-1 ring-line2">
            <h3 className="text-title3">On your phone</h3>
            <ul className="mt-4 space-y-4">
              <Fact icon={<MessageSquareText className="size-4" />}>Reads bank SMS and bank-app notifications</Fact>
              <Fact icon={<Smartphone className="size-4" />}>Picks out the payment on the device</Fact>
              <Fact icon={<Lock className="size-4" />}>Keeps its data encrypted on the device</Fact>
            </ul>
          </div>
          <div className="rounded-xl bg-[linear-gradient(160deg,var(--t-hero-plan-start)_30%,var(--t-hero-plan-end))] p-6 ring-1 ring-line2">
            <h3 className="text-title3">Sent to Trace</h3>
            <ul className="mt-4 space-y-4">
              <Fact icon={<Server className="size-4" />}>Only the amount, the merchant and the date</Fact>
              <Fact icon={<Ban className="size-4" />}>No ads, and no selling your data</Fact>
              <Fact icon={<Trash2 className="size-4" />}>Delete your account whenever you like</Fact>
            </ul>
          </div>
        </div>
      </div>
    </section>
  );
}
