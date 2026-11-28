import { type ReactNode, useEffect } from "react";
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withSequence, withTiming } from "react-native-reanimated";

/** Shakes its children sideways each time `trigger` changes (a failed attempt). Still under "reduce motion". */
export function Shake({ trigger, children }: { trigger: number; children: ReactNode }) {
  const reduced = useReducedMotion();
  const x = useSharedValue(0);
  useEffect(() => {
    if (trigger === 0 || reduced) return;
    // ~380 ms, decaying: the original app's Shake.
    x.value = withSequence(
      withTiming(-10, { duration: 50 }),
      withTiming(9, { duration: 70 }),
      withTiming(-6, { duration: 70 }),
      withTiming(4, { duration: 70 }),
      withTiming(-2, { duration: 60 }),
      withTiming(0, { duration: 60 }),
    );
  }, [trigger, reduced, x]);
  const style = useAnimatedStyle(() => ({ transform: [{ translateX: x.value }] }));
  return <Animated.View style={style}>{children}</Animated.View>;
}
