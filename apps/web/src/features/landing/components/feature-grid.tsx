import { BellRing, Gauge, MonitorSmartphone, ShieldCheck, Wallet } from "lucide-react";
import type { ReactNode } from "react";

function Feature({ icon, title, children, className }: { icon: ReactNode; title: string; children: ReactNode; className?: string }) {
  return (
    <div className={`rounded-xl bg-card p-7 ring-1 ring-line2 ${className ?? ""}`}>
      <span className="grid size-11 place-items-center rounded-full bg-card2 text-ink" aria-hidden="true">
        {icon}
      </span>
      <h3 className="mt-5 text-title3">{title}</h3>
      <p className="mt-2 text-callout text-ink2">{children}</p>
    </div>
  );
}

export function FeatureGrid() {
  return (
    <section className="page py-[clamp(4rem,9vw,9rem)]" aria-labelledby="features">
      <h2 id="features" className="max-w-2xl text-section">
        Calm about money, without the homework.
      </h2>
      <div className="mt-12 grid grid-cols-1 gap-4 md:grid-cols-6">
        <Feature className="md:col-span-3" icon={<BellRing className="size-5" />} title="Budgets that warn early">
          Set a monthly budget per category and a daily spend limit. Trace tells you while there's still time to change
          course, not after the month is gone.
        </Feature>
        <Feature className="md:col-span-3" icon={<Wallet className="size-5" />} title="Every account in one place">
          Bank accounts, credit cards, cash and wallets, with balances worked out from what you actually spent.
        </Feature>
        <Feature className="md:col-span-2" icon={<Gauge className="size-5" />} title="Fast, everywhere">
          Opens instantly and keeps working when the network doesn't.
        </Feature>
        <Feature className="md:col-span-2" icon={<MonitorSmartphone className="size-5" />} title="Web and Android">
          One account. Capture on your phone, review on a big screen.
        </Feature>
        <Feature className="md:col-span-2" icon={<ShieldCheck className="size-5" />} title="No bank logins">
          Trace never asks for your bank password or net-banking access.
        </Feature>
      </div>
    </section>
  );
}
