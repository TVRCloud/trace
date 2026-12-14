import { cn } from "@/lib/utils";

// An account or credit card face like the swipeable cards in the app: a
// gradient (colour lives in content), the chip and the contactless mark.
// Sample data, for show. `tone` picks the face.

const faces = {
  graphite: "bg-[linear-gradient(135deg,var(--t-brand-1),var(--t-brand-2))]",
  ember: "bg-[linear-gradient(135deg,var(--t-brand-2),var(--t-brand-3))]",
};

type Props = {
  tone: keyof typeof faces;
  bank: string;
  kind: string;
  last4: string;
  figure: string;
  figureNote: string;
  className?: string;
};

export function MockBankCard({ tone, bank, kind, last4, figure, figureNote, className }: Props) {
  return (
    <div
      className={cn(
        "relative aspect-[1.586] overflow-hidden rounded-[1.3em] p-[1.2em] text-white shadow-[0_0.6em_1.6em_-0.6em_rgb(17_17_19/0.45)] ring-1 ring-white/12",
        faces[tone],
        className,
      )}
    >
      <div className="flex items-start justify-between">
        <div>
          <p className="text-[1em] leading-tight font-semibold">{bank}</p>
          <p className="text-[0.72em] text-white/70">{kind}</p>
        </div>
        <svg viewBox="0 0 24 24" className="size-[1.5em] text-white/80" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round">
          <path d="M8 8.5a5 5 0 0 1 0 7M11.5 6a9 9 0 0 1 0 12M15 3.5a13 13 0 0 1 0 17" />
        </svg>
      </div>
      <span className="absolute top-[3.6em] left-[1.2em] grid h-[1.6em] w-[2.1em] grid-cols-2 gap-[0.12em] rounded-[0.35em] bg-white/25 p-[0.2em]">
        <span className="rounded-[0.1em] bg-white/35" />
        <span className="rounded-[0.1em] bg-white/35" />
        <span className="rounded-[0.1em] bg-white/35" />
        <span className="rounded-[0.1em] bg-white/35" />
      </span>
      <div className="absolute inset-x-[1.2em] bottom-[1em] flex items-end justify-between">
        <div>
          <p className="tabular text-[1.35em] leading-none font-semibold">{figure}</p>
          <p className="mt-[0.2em] text-[0.72em] text-white/70">{figureNote}</p>
        </div>
        <p className="tabular text-[0.75em] tracking-widest text-white/80">•••• {last4}</p>
      </div>
    </div>
  );
}
