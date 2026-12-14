import { Lock, Smartphone } from "lucide-react";
import type { ReactNode } from "react";

// One real payment followed through three stations. Sample data, for show.

function Step({ n, last, title, body, children }: { n: number; last?: boolean; title: string; body: string; children: ReactNode }) {
  return (
    <li className="flex flex-col">
      <div className="flex items-center gap-3" aria-hidden="true">
        <span className="tabular grid size-10 shrink-0 place-items-center rounded-full bg-primary text-subhead font-semibold text-primary-foreground">{n}</span>
        {!last && <span className="h-px flex-1 border-t border-dashed border-line" />}
      </div>
      <div className="mt-5 flex-1 rounded-xl bg-card p-5 ring-1 ring-line2" aria-hidden="true">
        {children}
      </div>
      <h3 className="mt-5 text-title3">{title}</h3>
      <p className="mt-2 max-w-[40ch] text-callout text-ink2">{body}</p>
    </li>
  );
}

export function HowItWorks() {
  return (
    <section id="how" className="page scroll-mt-4 py-[clamp(4rem,9vw,9rem)]" aria-labelledby="how-title">
      <h2 id="how-title" className="max-w-[18ch] text-section">
        Bank SMS in, a sorted ledger out.
      </h2>
      <ol className="mt-[clamp(2rem,4vw,3.5rem)] grid grid-cols-1 gap-x-[clamp(1.5rem,3vw,3rem)] gap-y-12 md:grid-cols-3">
        <Step n={1} title="Your bank texts you" body="Every card swipe, UPI payment and salary credit already arrives as an SMS. Bank-app notifications work too.">
          <p className="text-footnote font-semibold text-ink">HDFC Bank</p>
          <p className="mt-2 rounded-lg rounded-tl-sm bg-card2 p-3 text-footnote text-ink2">
            Rs.349.00 spent on card ending 4821 at SWIGGY on 14-12-2026.
          </p>
        </Step>
        <Step n={2} title="Trace reads it on your phone" body="Amount, merchant and date are picked out on the device. The message itself never leaves it.">
          <p className="flex items-center gap-2 text-footnote font-semibold text-ink">
            <Smartphone className="size-4" /> Read on this phone
          </p>
          <dl className="mt-3 grid grid-cols-[auto_1fr] gap-x-4 gap-y-1.5 text-footnote">
            <dt className="text-ink2">Amount</dt>
            <dd className="tabular font-medium text-ink">₹349</dd>
            <dt className="text-ink2">Merchant</dt>
            <dd className="font-medium text-ink">Swiggy</dd>
            <dt className="text-ink2">Date</dt>
            <dd className="font-medium text-ink">14 Dec</dd>
          </dl>
          <p className="mt-3 flex items-center gap-2 text-caption text-ink2">
            <Lock className="size-3.5" /> Encrypted on the device
          </p>
        </Step>
        <Step last n={3} title="It is logged and planned" body="The payment waits in Review for a quick check, then counts against today's number and your plan.">
          <div className="flex items-center gap-3">
            <span className="grid size-10 place-items-center rounded-full bg-[var(--t-row-amber)] text-subhead font-semibold text-white">S</span>
            <div className="min-w-0 flex-1">
              <p className="text-subhead text-ink">Swiggy</p>
              <p className="text-caption text-ink2">Food · logged just now</p>
            </div>
            <p className="tabular text-subhead text-ink">−₹349</p>
          </div>
          <div className="mt-4 rounded-lg bg-card2 p-3">
            <p className="text-caption text-ink2">Left to spend today</p>
            <p className="tabular font-display text-title2 text-ink">₹840</p>
          </div>
        </Step>
      </ol>
    </section>
  );
}
