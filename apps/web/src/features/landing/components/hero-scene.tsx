import { MockBankCard } from "@/components/marketing/mock-bank-card";
import { MockPlanCard } from "@/components/marketing/mock-plan-card";
import { MockReviewCard } from "@/components/marketing/mock-review-card";
import { MockSpendCard } from "@/components/marketing/mock-spend-card";
import { OrbitLines } from "@/components/marketing/orbit-lines";

// Trace's real screens, floating at slight angles over thin orbit lines. The
// scene is 52em wide (34em on a phone, so the outer cards peek in from the
// edge) and 1em is a fraction of the container width, so everything scales
// with the window. Positions, sizes and angles are in em. One load-in, staggered.

type Float = { left: number; top: number; width: number; rotate: number; delay: number; z: number };

const place = (f: Float) => ({
  left: `${f.left}em`,
  top: `${f.top}em`,
  width: `${f.width}em`,
  rotate: `${f.rotate}deg`,
  animationDelay: `${f.delay}ms`,
  zIndex: f.z,
});

const spend: Float = { left: 0, top: 10, width: 25, rotate: -5, delay: 80, z: 2 };
const bank: Float = { left: 26, top: 0, width: 23, rotate: 6, delay: 200, z: 1 };
const credit: Float = { left: 30, top: 13.5, width: 21, rotate: -4, delay: 320, z: 3 };
const review: Float = { left: 5, top: 29, width: 27, rotate: 3, delay: 440, z: 4 };
const plan: Float = { left: 33, top: 31, width: 18.5, rotate: -3, delay: 560, z: 5 };

function Floating({ f, children }: { f: Float; children: React.ReactNode }) {
  return (
    <div className="absolute animate-[card-in_800ms_var(--ease-settle)_both]" style={place(f)}>
      {children}
    </div>
  );
}

export function HeroScene() {
  return (
    <div>
      <div className="@container relative" aria-hidden="true">
        <div className="relative h-[48em] [font-size:calc(100cqw/34)] sm:[font-size:calc(100cqw/52)]">
          <OrbitLines className="w-[52em] max-w-none" />
          <Floating f={bank}>
            <MockBankCard tone="graphite" bank="HDFC Bank" kind="Savings account" last4="4821" figure="₹48,230" figureNote="Balance" />
          </Floating>
          <Floating f={spend}>
            <MockSpendCard />
          </Floating>
          <Floating f={credit}>
            <MockBankCard tone="ember" bank="ICICI Bank" kind="Credit card" last4="2207" figure="₹4,500 owed" figureNote="Due on 5 Jan" />
          </Floating>
          <Floating f={review}>
            <MockReviewCard />
          </Floating>
          <Floating f={plan}>
            <MockPlanCard />
          </Floating>
        </div>
      </div>
      <p className="sr-only">
        Examples of Trace screens: ₹840 left to spend today out of ₹993 a day, an HDFC account, an ICICI credit card with ₹4,500 owed, a Swiggy payment
        of ₹349 waiting for review, and a needs, wants and savings plan.
      </p>
      <p className="mt-2 text-end text-caption text-ink2">Sample data, shown for illustration.</p>
    </div>
  );
}
