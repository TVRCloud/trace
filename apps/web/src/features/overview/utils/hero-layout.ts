/**
 * Home's hero row on wide windows has one fixed, fluid height that the real hero, its skeleton and the side column all
 * share, so the answer arriving never moves anything (states.md section 2). The hero fills it; the side column fills it
 * too: Needs you keeps its natural height and Bills takes the rest and clips. Below 64rem everything stacks naturally.
 */
export const HERO_ROW = "grid grid-cols-1 gap-4.5 lg:h-[clamp(26rem,32vw,32rem)] lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)] lg:grid-rows-[minmax(0,1fr)]";

/** The column beside the hero (Needs you over Bills). */
export const HERO_SIDE = "flex min-h-0 min-w-0 flex-col gap-4.5";
