import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { ArrowRight, BellRing, Gauge, MessageSquareText, MonitorSmartphone, ShieldCheck, Wallet } from "lucide-react";
import type { ReactNode } from "react";
import { BrandLockup, BrandMark } from "@/components/brand-mark";
import { ThemeToggle } from "@/components/theme-toggle";
import { Button } from "@/components/ui/button";
import { sessionQuery } from "@/features/auth/session";
import { HeroCard } from "./hero-card";

export function LandingPage() {
  // Non-blocking: the page renders at once; the header switches to "Open Trace" when signed in.
  const { data: session } = useQuery(sessionQuery);
  const signedIn = !!session;

  return (
    <div className="min-h-dvh overflow-x-clip">
      <Nav signedIn={signedIn} />
      <main>
        <Hero signedIn={signedIn} />
        <HowItWorks />
        <Features />
        <Privacy />
        <FinalCta signedIn={signedIn} />
      </main>
      <Footer />
    </div>
  );
}

function Nav({ signedIn }: { signedIn: boolean }) {
  return (
    <header className="sticky top-0 z-20 border-b border-transparent bg-background/75 backdrop-blur-xl supports-[backdrop-filter]:bg-background/60">
      <nav className="mx-auto flex h-16 max-w-[1120px] items-center justify-between px-4 sm:px-6" aria-label="Main">
        <Link to="/" aria-label="Trace home" className="rounded-md outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
          <BrandLockup />
        </Link>
        <div className="flex items-center gap-1 sm:gap-2">
          <ThemeToggle />
          {signedIn ? (
            <Button asChild>
              <Link to="/app">Open Trace</Link>
            </Button>
          ) : (
            <>
              <Button asChild variant="ghost" className="hidden sm:inline-flex">
                <Link to="/sign-in">Sign in</Link>
              </Button>
              <Button asChild>
                <Link to="/sign-up">Get started</Link>
              </Button>
            </>
          )}
        </div>
      </nav>
    </header>
  );
}

function Hero({ signedIn }: { signedIn: boolean }) {
  return (
    <section className="relative">
      {/* Lamplight: warm ember from the top, as on the mobile onboarding. */}
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-x-0 -top-16 -z-10 h-[620px] bg-[radial-gradient(55%_60%_at_70%_0%,color-mix(in_srgb,var(--t-hero)_22%,transparent),transparent_70%)]"
      />
      <div className="mx-auto grid max-w-[1120px] items-center gap-14 px-4 pt-14 pb-20 sm:px-6 lg:grid-cols-[1.1fr_0.9fr] lg:pt-24 lg:pb-28">
        <div className="animate-in fade-in slide-in-from-bottom-3 duration-700 ease-settle">
          <p className="inline-flex items-center gap-2 rounded-full bg-card px-3.5 py-1.5 text-[13px] font-medium text-ink2 ring-1 ring-line2">
            <MessageSquareText className="size-4 text-link" aria-hidden="true" />
            Built for Indian bank alerts
          </p>
          <h1 className="mt-6 text-[44px] leading-[1.02] font-bold tracking-[-0.035em] sm:text-[60px] lg:text-[68px]">
            Every rupee
            <br />
            leaves a <span className="text-link">trace</span>.
          </h1>
          <p className="mt-6 max-w-[34rem] text-[18px] leading-[1.5] text-ink2 sm:text-[19px]">
            Trace turns the SMS your bank already sends into a clear picture of where your money goes. No bank logins.
            No typing every chai.
          </p>
          <div className="mt-9 flex flex-col gap-3 sm:flex-row">
            {signedIn ? (
              <Button asChild size="lg">
                <Link to="/app">
                  Open Trace <ArrowRight />
                </Link>
              </Button>
            ) : (
              <>
                <Button asChild size="lg">
                  <Link to="/sign-up">
                    Create your free account <ArrowRight />
                  </Link>
                </Button>
                <Button asChild size="lg" variant="secondary">
                  <Link to="/sign-in">I have an account</Link>
                </Button>
              </>
            )}
          </div>
        </div>
        <div className="relative mx-auto w-full max-w-[420px] animate-in fade-in slide-in-from-bottom-6 delay-150 duration-700 ease-settle fill-mode-both">
          <HeroCard />
          <div className="absolute -bottom-14 -left-8 hidden items-center gap-3 rounded-lg bg-card/90 p-3 pr-4 shadow-[0_18px_40px_-18px_rgb(0_0_0/0.35)] ring-1 ring-line2 backdrop-blur-md sm:flex">
            <BrandMark className="size-9" />
            <div>
              <p className="text-[13px] font-semibold text-ink">Payment captured</p>
              <p className="text-[12px] text-ink2">₹412 at Swiggy · HDFC ···4821</p>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}

const steps = [
  {
    title: "Your bank texts you",
    body: "Every card swipe, UPI payment and salary credit already arrives as an SMS.",
  },
  {
    title: "Trace reads it on your phone",
    body: "Amount, merchant, account and date, picked out in a moment. You don't type anything.",
  },
  {
    title: "It lands in your ledger",
    body: "Categorised, counted against your budgets, and on every device you use.",
  },
];

function HowItWorks() {
  return (
    <section className="border-y border-line2 bg-card/50" aria-labelledby="how">
      <div className="mx-auto max-w-[1120px] px-4 py-20 sm:px-6">
        <h2 id="how" className="max-w-xl text-[34px] leading-[1.1] font-bold tracking-[-0.025em] sm:text-[40px]">
          From SMS to sorted, on its own.
        </h2>
        <ol className="mt-12 grid gap-8 md:grid-cols-3 md:gap-6">
          {steps.map((step, i) => (
            <li key={step.title} className="relative">
              <span className="tabular font-display text-[15px] font-bold text-link" aria-hidden="true">
                0{i + 1}
              </span>
              <h3 className="mt-3 text-[22px] font-semibold tracking-[-0.02em]">{step.title}</h3>
              <p className="mt-2 text-[16px] leading-[1.55] text-ink2">{step.body}</p>
            </li>
          ))}
        </ol>
      </div>
    </section>
  );
}

function Feature({ icon, title, children, className }: { icon: ReactNode; title: string; children: ReactNode; className?: string }) {
  return (
    <div className={`rounded-xl bg-card p-7 ring-1 ring-line2 ${className ?? ""}`}>
      <span className="grid size-11 place-items-center rounded-full bg-card2 text-ink" aria-hidden="true">
        {icon}
      </span>
      <h3 className="mt-5 text-[20px] font-semibold tracking-[-0.015em]">{title}</h3>
      <p className="mt-2 text-[16px] leading-[1.55] text-ink2">{children}</p>
    </div>
  );
}

function Features() {
  return (
    <section className="mx-auto max-w-[1120px] px-4 py-24 sm:px-6" aria-labelledby="features">
      <h2 id="features" className="max-w-2xl text-[34px] leading-[1.1] font-bold tracking-[-0.025em] sm:text-[40px]">
        Calm about money, without the homework.
      </h2>
      <div className="mt-12 grid gap-4 md:grid-cols-6">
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

function Privacy() {
  return (
    <section className="px-4 sm:px-6" aria-labelledby="privacy">
      <div
        className="relative isolate mx-auto max-w-[1120px] overflow-hidden rounded-xl px-6 py-16 text-hero-ink sm:px-14"
        style={{ background: "linear-gradient(160deg, var(--t-hero-from), var(--t-hero-to))" }}
      >
        <div
          aria-hidden="true"
          className="absolute inset-0 -z-10 bg-[radial-gradient(60%_80%_at_100%_100%,color-mix(in_srgb,var(--t-fixed-glow-ember)_35%,transparent),transparent_70%),radial-gradient(50%_60%_at_0%_0%,color-mix(in_srgb,var(--t-fixed-glow-slate)_35%,transparent),transparent_70%)]"
        />
        <ShieldCheck className="size-8 text-[var(--t-fixed-glow-gold)]" aria-hidden="true" />
        <h2 id="privacy" className="mt-5 max-w-2xl text-[32px] leading-[1.1] font-bold tracking-[-0.025em] text-hero-ink sm:text-[40px]">
          Your messages stay on your phone.
        </h2>
        <p className="mt-5 max-w-2xl text-[17px] leading-[1.55] text-hero-ink2">
          Trace reads bank alerts on your device and keeps only the transaction: amount, merchant, account and time.
          Your SMS inbox is never uploaded, and nothing is sold or shared. Ever.
        </p>
      </div>
    </section>
  );
}

function FinalCta({ signedIn }: { signedIn: boolean }) {
  return (
    <section className="mx-auto max-w-[1120px] px-4 py-24 text-center sm:px-6">
      <BrandMark className="mx-auto size-16" />
      <h2 className="mx-auto mt-6 max-w-xl text-[34px] leading-[1.1] font-bold tracking-[-0.025em] sm:text-[44px]">
        See where it all goes.
      </h2>
      <p className="mx-auto mt-4 max-w-md text-[17px] text-ink2">Free to use. Set up in a minute.</p>
      <div className="mt-8 flex justify-center">
        <Button asChild size="lg">
          {signedIn ? (
            <Link to="/app">
              Open Trace <ArrowRight />
            </Link>
          ) : (
            <Link to="/sign-up">
              Create your free account <ArrowRight />
            </Link>
          )}
        </Button>
      </div>
    </section>
  );
}

function Footer() {
  return (
    <footer className="border-t border-line2">
      <div className="mx-auto flex max-w-[1120px] flex-col items-center justify-between gap-4 px-4 py-8 text-[14px] text-ink3 sm:flex-row sm:px-6">
        <BrandLockup className="scale-90" />
        <p>© {new Date().getFullYear()} Trace. Every rupee leaves a trace.</p>
      </div>
    </footer>
  );
}
