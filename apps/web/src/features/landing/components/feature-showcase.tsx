import { FeatureRow } from "./feature-row";
import { MockBankCard } from "@/components/marketing/mock-bank-card";
import { MockBillsCard } from "@/components/marketing/mock-bills-card";
import { MockPlanCard } from "@/components/marketing/mock-plan-card";
import { MockRecapCard } from "@/components/marketing/mock-recap-card";
import { MockSpendCard } from "@/components/marketing/mock-spend-card";

/** Five real screens, each with a line or two of plain copy. Sample data, for show. */
export function FeatureShowcase() {
  return (
    <section id="features" className="page scroll-mt-4 pb-[clamp(4rem,9vw,9rem)]" aria-labelledby="features-title">
      <h2 id="features-title" className="max-w-[20ch] text-section">
        Everything you need to know what is left.
      </h2>
      <div className="mt-[clamp(2rem,4vw,3.5rem)] flex flex-col gap-[clamp(2.5rem,6vw,6rem)]">
        <FeatureRow
          wash="home"
          title="Know what you can spend today"
          body="Your monthly budget becomes one daily number. See what is left before you buy, not after the month is gone."
          alt="Example: ₹840 left to spend today out of ₹993 a day, with a track of the month."
        >
          <MockSpendCard />
        </FeatureRow>
        <FeatureRow
          flip
          wash="plan"
          title="A plan for every salary"
          body="Split what you earn into needs, wants and savings. Each bar fills as the month goes, so you see where you stand."
          alt="Example: a plan with bars for needs, wants and savings."
        >
          <MockPlanCard />
        </FeatureRow>
        <FeatureRow
          wash="home"
          title="Bills that remind you"
          body="Add the bills that come back each month. Trace sends a push reminder before each one is due."
          alt="Example: a reminder that the electricity bill is due tomorrow, above a list of upcoming bills."
        >
          <MockBillsCard />
        </FeatureRow>
        <FeatureRow
          flip
          wash="plan"
          title="A recap every week"
          body="See what you spent, how it compares with last week and which days were the heavy ones."
          alt="Example: ₹8,420 spent this week, ₹1,230 less than last week, with a bar for each day."
        >
          <MockRecapCard />
        </FeatureRow>
        <FeatureRow
          wash="home"
          title="Every account and card"
          body="Bank accounts, credit cards, cash and wallets in one place. A credit card shows what you owe, not a confusing minus."
          alt="Example: an HDFC savings account and an ICICI credit card with ₹4,500 owed."
        >
          <div className="space-y-[1em]">
            <MockBankCard tone="graphite" bank="HDFC Bank" kind="Savings account" last4="4821" figure="₹48,230" figureNote="Balance" className="-rotate-2" />
            <MockBankCard tone="ember" bank="ICICI Bank" kind="Credit card" last4="2207" figure="₹4,500 owed" figureNote="Due on 5 Jan" className="translate-x-[1.5em] rotate-2" />
          </div>
        </FeatureRow>
      </div>
    </section>
  );
}
