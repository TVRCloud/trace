// Keyboard rules of a radio group (WAI-ARIA authoring practices), kept pure so
// they are tested: one tab stop on the selected choice, and the arrow keys,
// Home and End move between choices, skipping disabled ones and wrapping.

export type RadioState = { checked: boolean; disabled: boolean };

/** The index that holds the group's tab stop: the selected choice, else the first one that can be used; -1 when none can. */
export function tabStop(states: readonly RadioState[]): number {
  const checked = states.findIndex((s) => s.checked && !s.disabled);
  return checked >= 0 ? checked : states.findIndex((s) => !s.disabled);
}

/** Where a key moves from `from`, or null when the key isn't one of the group's (or nothing else can be reached). */
export function nextRadio(states: readonly RadioState[], from: number, key: string): number | null {
  const usable = states.map((s, i) => (s.disabled ? -1 : i)).filter((i) => i >= 0);
  if (usable.length === 0) return null;
  if (key === "Home") return usable[0] ?? null;
  if (key === "End") return usable[usable.length - 1] ?? null;
  const step = key === "ArrowRight" || key === "ArrowDown" ? 1 : key === "ArrowLeft" || key === "ArrowUp" ? -1 : 0;
  if (step === 0) return null;
  for (let n = 1; n <= states.length; n++) {
    const i = (from + step * n + states.length * n) % states.length;
    if (!states[i]?.disabled) return i;
  }
  return null;
}
