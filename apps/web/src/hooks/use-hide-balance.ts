import { useCallback, useSyncExternalStore } from "react";
import { getHidden, setHidden, subscribeHidden } from "@/lib/hide-balance-store";
import { maskMoney } from "@/utils/mask-money";

/** Whether figures are hidden, a toggle, and `mask(text)`, which swaps every amount in a string for dots while hidden. */
export function useHideBalance() {
  const hidden = useSyncExternalStore(subscribeHidden, getHidden, () => false);
  const toggle = useCallback(() => setHidden(!getHidden()), []);
  const mask = useCallback((text: string) => (hidden ? maskMoney(text) : text), [hidden]);
  return { hidden, toggle, mask };
}
