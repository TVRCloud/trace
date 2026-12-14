import { HeroSurface } from "@/components/brand/hero-surface";
import { SkeletonText } from "@/components/ui/skeleton-text";
import { HERO_CLASS } from "./left-today-hero";

const BONE = "bg-hero-line";

/**
 * The Home hero while loading: the same surface, padding and inner structure as `LeftTodayHero` (label and pill, the
 * figure, the track with its month line, the link), each piece cut from text of the real size (`SkeletonText`), so the
 * height is the hero's own at every width. On wide windows the hero row has one fixed height
 * (`HERO_ROW`) shared with the real hero, so nothing moves when the answer arrives.
 */
export function HomeHeroSkeleton({ label }: { label: string }) {
  return (
    <HeroSurface tone="home" aria-busy="true" className={HERO_CLASS}>
      <span className="sr-only" role="status">
        {label}
      </span>
      <div aria-hidden="true" className="relative flex items-center justify-between gap-3">
        <span className="text-subhead">
          <SkeletonText className={BONE}>Left to spend today</SkeletonText>
        </span>
        <span className={`shrink-0 rounded-full px-2.5 py-1 text-caption text-transparent ${BONE}`}>On pace</span>
      </div>
      <p aria-hidden="true" className="relative flex flex-wrap items-baseline gap-x-3.5 gap-y-1">
        <span className="tabular font-display text-figure-lg">
          <SkeletonText className={BONE}>₹0,000</SkeletonText>
        </span>
        <span className="tabular text-callout">
          <SkeletonText className={BONE}>of ₹0,000 today</SkeletonText>
        </span>
      </p>
      <div aria-hidden="true" className="relative max-w-[22rem]">
        <div className={`h-2.5 rounded-full ${BONE}`} />
        <div className="mt-2.5 flex flex-wrap justify-between gap-x-3 text-footnote">
          <SkeletonText className={BONE}>₹00,000 left this month</SkeletonText>
          <SkeletonText className={BONE}>00 days to go</SkeletonText>
        </div>
      </div>
      <span aria-hidden="true" className="relative mt-auto inline-flex items-center gap-1.5 text-subhead font-medium">
        <SkeletonText className={BONE}>How this is worked out</SkeletonText>
      </span>
    </HeroSurface>
  );
}
