import { MockBankCard } from "@/components/marketing/mock-bank-card";
import { MockReviewCard } from "@/components/marketing/mock-review-card";
import { MockSpendCard } from "@/components/marketing/mock-spend-card";
import { OrbitLines } from "@/components/marketing/orbit-lines";

// The wide-screen side of the auth pages: a framed panel that echoes the
// landing hero (ember and sea-green wash, Trace's own screens floating over
// orbit lines). Decorative, so hidden from assistive tech. 1em is a fraction
// of the panel width, so the scene scales with the window.

type Float = { left: number; top: number; width: number; rotate: number; delay: number; z: number };

const place = (f: Float) => ({
  left: `${f.left}em`,
  top: `${f.top}em`,
  width: `${f.width}em`,
  rotate: `${f.rotate}deg`,
  animationDelay: `${f.delay}ms`,
  zIndex: f.z,
});

const spend: Float = { left: 0, top: 2, width: 22, rotate: -4, delay: 80, z: 2 };
const bank: Float = { left: 15, top: 15, width: 20, rotate: 5, delay: 220, z: 3 };
const review: Float = { left: 1, top: 27, width: 25, rotate: 2, delay: 360, z: 4 };

function Floating({ f, children }: { f: Float; children: React.ReactNode }) {
  return (
    <div className="absolute animate-[card-in_800ms_var(--ease-settle)_both]" style={place(f)}>
      {children}
    </div>
  );
}

export function AuthPanel() {
  return (
    <aside className="hidden p-[clamp(0.5rem,1.2vw,1.25rem)] lg:block" aria-hidden="true">
      <div className="relative isolate flex h-full flex-col justify-between gap-[clamp(1.5rem,3vw,3rem)] overflow-hidden rounded-[clamp(1.5rem,2.5vw,2.5rem)] bg-[radial-gradient(90%_80%_at_90%_10%,var(--t-hero-plan-end),transparent_70%),var(--t-hero-home-end)] px-[clamp(1.5rem,3.5vw,4rem)] pt-[clamp(2rem,4vw,4.5rem)] ring-1 ring-line2">
        <p className="max-w-[16ch] font-display text-section text-ink">Your money, logged by itself.</p>
        <div className="@container relative mx-auto w-full max-w-[44rem]">
          <div className="relative h-[42em] [font-size:calc(100cqw/36)]">
            <OrbitLines className="w-[36em] max-w-none" />
            <Floating f={spend}>
              <MockSpendCard />
            </Floating>
            <Floating f={bank}>
              <MockBankCard tone="ember" bank="ICICI Bank" kind="Credit card" last4="2207" figure="₹4,500 owed" figureNote="Due on 5 Jan" />
            </Floating>
            <Floating f={review}>
              <MockReviewCard />
            </Floating>
          </div>
        </div>
        <p className="pb-4 text-end text-caption text-ink2">Sample data, shown for illustration.</p>
      </div>
    </aside>
  );
}
