import { createContext, type ReactNode, useContext } from "react";
import { type SharedValue, useAnimatedScrollHandler, useSharedValue } from "react-native-reanimated";

// The tab bar and New entry button slide away while scrolling down and come
// back on scroll up, at the top, or on a short page (original app_shell.dart
// _onScroll). Tab screens report their scroll here; pushed screens don't.

const BarVisibility = createContext<SharedValue<number> | null>(null);

export function BarVisibilityProvider({ shown, children }: { shown: SharedValue<number>; children: ReactNode }) {
  return <BarVisibility.Provider value={shown}>{children}</BarVisibility.Provider>;
}

/** 1 = bar shown, 0 = hidden. Null outside the tab shell. */
export function useBarShown(): SharedValue<number> | null {
  return useContext(BarVisibility);
}

/** A scroll handler that hides the bar after 48 of downward travel and shows it on 6 up, at the top or on a short page. */
export function useBarScrollHandler(onScrollY?: SharedValue<number>) {
  const shown = useBarShown();
  const last = useSharedValue(0);
  const down = useSharedValue(0);
  return useAnimatedScrollHandler((e) => {
    const y = e.contentOffset.y;
    if (onScrollY) onScrollY.value = y;
    if (!shown) return;
    const d = y - last.value;
    last.value = y;
    const atTop = y <= 8;
    const short = e.contentSize.height <= e.layoutMeasurement.height;
    if (atTop || short || d < -6) {
      down.value = 0;
      shown.value = 1;
    } else if (d > 0) {
      down.value += d;
      if (down.value > 48) shown.value = 0;
    }
  });
}
