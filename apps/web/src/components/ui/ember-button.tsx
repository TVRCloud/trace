// Home redesign's two button looks, as classes for `<Button variant="ghost" className={...}>` (or `asChild` over a Link):
// the ember (the one main action of a panel) and the well (a quiet one beside it). 14 px corners, not a pill.

/** The main action of a panel: the ember gradient with a soft glow and a top highlight; `on-hero` text (4.5:1, tested). */
export const EMBER_BUTTON =
  "h-auto gap-2 rounded-control bg-gradient-to-b from-ember-start to-hero px-4 py-2.5 text-footnote font-extrabold text-on-hero shadow-[0_0.5rem_1.25rem_color-mix(in_oklab,var(--t-hero)_28%,transparent),inset_0_1px_0_color-mix(in_oklab,var(--t-fixed-white)_35%,transparent)] hover:text-on-hero hover:brightness-105 pointer-coarse:min-h-11";

/** A quiet action beside it: the well surface with a hairline. */
export const WELL_BUTTON = "h-auto gap-2 rounded-control bg-well px-4 py-2.5 text-footnote font-extrabold text-ink ring-1 ring-line2 hover:bg-card2 pointer-coarse:min-h-11";
