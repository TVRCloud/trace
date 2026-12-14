import { MarketingFrame } from "@/components/marketing/marketing-frame";
import { MockBankCard } from "@/components/marketing/mock-bank-card";
import { MockReviewCard } from "@/components/marketing/mock-review-card";
import { MockSpendCard } from "@/components/marketing/mock-spend-card";
import { OrbitLines } from "@/components/marketing/orbit-lines";

// The wide-screen side of the auth pages: a framed panel that echoes the
// landing hero (ember and sea-green wash, Trace's own screens floating over
// orbit lines). Decorative, so hidden from assistive tech. The scene scales
// from the panel's width and height (see .scene in index.css), so it never
// runs past the panel.

type Float = { left: number; top: number; width: number; rotate: number; delay: number; z: number };

const place = (f: Float) => ({
  left: `${f.left}em`,
  top: `${f.top}em`,
  width: `${f.width}em`,
  rotate: `${f.rotate}deg`,
  animationDelay: `${f.delay}ms`,
  zIndex: f.z,
});

const spend: Float = { left: 0, top: 1, width: 22, rotate: -4, delay: 80, z: 2 };
const bank: Float = { left: 15, top: 14.5, width: 20, rotate: 5, delay: 220, z: 3 };
const review: Float = { left: 1, top: 26.5, width: 25, rotate: 2, delay: 360, z: 4 };

function Floating({ f, children }: { f: Float; children: React.ReactNode }) {
  return (
    <div className="absolute animate-[card-in_800ms_var(--ease-settle)_both]" style={place(f)}>
      {children}
    </div>
  );
}

export function AuthPanel() {
  return (
    <aside className="hidden p-[var(--frame-gap)] [--frame-gap:clamp(0.5rem,1.2vw,1.25rem)] lg:block" aria-hidden="true">
      <MarketingFrame className="flex h-full flex-col p-[clamp(1.5rem,3vw,3rem)]">
        <div className="scene-stage min-h-0 flex-1" style={{ "--sw": 36, "--sh": 44 } as React.CSSProperties}>
          <div className="scene">
            <OrbitLines className="max-w-none" />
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
      </MarketingFrame>
    </aside>
  );
}
