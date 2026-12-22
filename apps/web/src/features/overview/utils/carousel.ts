/** The stacked card, as the approved mockup draws it (rem): each card behind sits one step higher and one inset further in. */
const STEP_REM = 1.875;
const INSET_REM = 0.9375;
/** Where the front card starts when others sit behind it (62px in the mockup). */
const FRONT_TOP_REM = 3.875;
const FRONT_HEIGHT_REM = 12.5;
const BACK_HEIGHT_REM = 5;
/** Cards behind the front one that are drawn; the rest sit under the last of them. */
export const MAX_BEHIND = 2;

export type CarouselSlot = {
  /** 0 is the front card; 1 is the next one forward, 2 the one after. */
  slot: number;
  front: boolean;
  /** Further back than the stack shows: drawn under the last card, invisible, out of reach. */
  hidden: boolean;
  topRem: number;
  insetRem: number;
  heightRem: number;
  zIndex: number;
};

/** Which slot of the stack each of `count` cards is in, when card `active` is in front. Card i + 1 is always behind card i. */
export function carouselSlots(count: number, active: number): CarouselSlot[] {
  const hasBehind = count > 1;
  return Array.from({ length: count }, (_, i) => {
    const slot = (((i - active) % count) + count) % count;
    if (slot === 0) return { slot, front: true, hidden: false, topRem: hasBehind ? FRONT_TOP_REM : 0, insetRem: 0, heightRem: FRONT_HEIGHT_REM, zIndex: MAX_BEHIND + 1 };
    const shown = Math.min(slot, MAX_BEHIND);
    return {
      slot,
      front: false,
      hidden: slot > MAX_BEHIND,
      topRem: (MAX_BEHIND - shown) * STEP_REM,
      insetRem: shown * INSET_REM,
      heightRem: BACK_HEIGHT_REM,
      zIndex: MAX_BEHIND + 1 - shown,
    };
  });
}

/** Height of the box that holds the stack, so the cards under it never move. */
export function carouselHeightRem(count: number): number {
  return (count > 1 ? FRONT_TOP_REM : 0) + FRONT_HEIGHT_REM;
}

/** The active card after `delta` steps, wrapping round. */
export function stepActive(active: number, delta: number, count: number): number {
  if (count <= 0) return 0;
  return (((active + delta) % count) + count) % count;
}

/** "1 of 3". */
export function positionText(active: number, count: number): string {
  return `${active + 1} of ${count}`;
}
