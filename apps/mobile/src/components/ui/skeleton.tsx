import { radii } from "@trace/ui-tokens";
import { Fragment, useEffect } from "react";
import { StyleSheet, View, type ViewStyle } from "react-native";
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withRepeat, withTiming } from "react-native-reanimated";
import { useTheme } from "@/hooks/use-theme";

/** A pulsing placeholder block (old Skeleton): card2, radius 22 by default. Holds still under reduce motion. */
export function Skeleton({ height, radius = radii.row, style }: { height: number; radius?: number; style?: ViewStyle }) {
  const { c } = useTheme();
  const reduced = useReducedMotion();
  const o = useSharedValue(1);
  useEffect(() => {
    if (!reduced) o.value = withRepeat(withTiming(0.55, { duration: 900 }), -1, true);
  }, [o, reduced]);
  const pulse = useAnimatedStyle(() => ({ opacity: o.value }));
  return <Animated.View style={[{ height, borderRadius: radius, backgroundColor: c.card2 }, pulse, style]} />;
}

/** Rows of placeholders in a card (old SkeletonRows): 44 circle, two bars, a figure. */
export function SkeletonRows({ count = 3 }: { count?: number }) {
  const { c } = useTheme();
  const bar = (w: number, h: number) => <View style={{ width: w, height: h, borderRadius: h / 2, backgroundColor: c.card2 }} />;
  return (
    <View style={[styles.card, { backgroundColor: c.card }]} accessibilityLabel="Loading" accessibilityState={{ busy: true }}>
      {Array.from({ length: count }, (_, i) => (
        <Fragment key={i}>
          {i > 0 ? <View style={{ height: 1, marginLeft: 72, backgroundColor: c.line2 }} /> : null}
          <View style={styles.row}>
            <View style={[styles.dot, { backgroundColor: c.card2 }]} />
            <View style={styles.lines}>
              {bar(120, 14)}
              {bar(80, 11)}
            </View>
            {bar(56, 14)}
          </View>
        </Fragment>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  card: { borderRadius: radii.row, overflow: "hidden" },
  row: { flexDirection: "row", alignItems: "center", gap: 12, paddingHorizontal: 16, paddingVertical: 12 },
  dot: { width: 44, height: 44, borderRadius: 22 },
  lines: { flex: 1, gap: 8 },
});
