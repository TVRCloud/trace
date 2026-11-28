import { radii } from "@trace/ui-tokens";
import { StyleSheet, View } from "react-native";
import Animated, { type SharedValue, interpolateColor, useAnimatedStyle } from "react-native-reanimated";
import { useTheme } from "@/hooks/use-theme";
import { withAlpha } from "@/utils/with-alpha";

function Dot({ i, x, width }: { i: number; x: SharedValue<number>; width: number }) {
  const { c } = useTheme();
  const style = useAnimatedStyle(() => {
    const on = 1 - Math.min(1, Math.abs(x.value / width - i));
    return { width: 8 + 18 * on, backgroundColor: interpolateColor(on, [0, 1], [withAlpha(c.ink3, 0.4), c.primary]) };
  });
  return <Animated.View style={[styles.dot, style]} />;
}

/** Page indicator: the current dot stretches into a pill as you swipe. */
export function PageDots({ count, x, width }: { count: number; x: SharedValue<number>; width: number }) {
  return (
    <View style={styles.row} accessibilityRole="progressbar" accessibilityLabel={`${count} pages`}>
      {Array.from({ length: count }, (_, i) => (
        <Dot key={i} i={i} x={x} width={width} />
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", justifyContent: "center", gap: 6 },
  dot: { height: 8, borderRadius: radii.sm / 3 },
});
