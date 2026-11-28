import { space } from "@trace/ui-tokens";
import { useEffect } from "react";
import { StyleSheet, View } from "react-native";
import Animated, {
  Easing,
  type SharedValue,
  useAnimatedProps,
  useReducedMotion,
  useSharedValue,
  withTiming,
} from "react-native-reanimated";
import Svg, { Circle, Path } from "react-native-svg";
import { CategoryTile, categoryStyle } from "@/components/brand/category-tile";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { moneyText } from "@/theme/typography";
import { arcPath } from "../utils/geometry";

const AnimatedPath = Animated.createAnimatedComponent(Path);
const SIZE = 230;
const STROKE = 26;
const R = (SIZE - STROKE) / 2;
const GAP = 0.05;

const DONUT = [
  ["groceries", 0.35],
  ["shopping", 0.27],
  ["food", 0.19],
  ["transport", 0.12],
  ["entertainment", 0.07],
] as const;

function Slice({ progress, index, color }: { progress: SharedValue<number>; index: number; color: string }) {
  const props = useAnimatedProps(() => {
    let before = 0;
    for (let i = 0; i < index; i++) before += DONUT[i]![1] * Math.PI * 2;
    const full = DONUT[index]![1] * Math.PI * 2;
    const total = Math.PI * 2 * progress.value;
    const sweep = Math.min(full, Math.max(0, total - before)) - GAP;
    const start = -Math.PI / 2 + before;
    return { d: sweep > 0 ? arcPath(SIZE / 2, SIZE / 2, R, start + GAP / 2, sweep) : "M 0 0", strokeOpacity: sweep > 0 ? 1 : 0 };
  });
  return <AnimatedPath fill="none" stroke={color} strokeWidth={STROKE} animatedProps={props} />;
}

/** Tour page 3: a donut that fills in category by category, with its legend. */
export function InsightVisual() {
  const { c } = useTheme();
  const reduced = useReducedMotion();
  const progress = useSharedValue(reduced ? 1 : 0);
  useEffect(() => {
    if (!reduced) progress.value = withTiming(1, { duration: 1400, easing: Easing.out(Easing.cubic) });
  }, [progress, reduced]);

  return (
    <View style={styles.center}>
      <View style={styles.stage}>
        <Svg width={SIZE} height={SIZE} style={StyleSheet.absoluteFill}>
          <Circle cx={SIZE / 2} cy={SIZE / 2} r={R} fill="none" stroke={c.card2} strokeWidth={STROKE} />
          {DONUT.map(([category], i) => (
            <Slice key={category} progress={progress} index={i} color={categoryStyle(category).color} />
          ))}
        </Svg>
        <Text variant="footnote" tone="ink3">
          This month
        </Text>
        <Text style={[moneyText(30), { color: c.ink, marginTop: 2 }]}>₹23,450</Text>
      </View>
      <View style={styles.legend}>
        {["groceries", "shopping", "food"].map((category) => (
          <CategoryTile key={category} category={category} size={40} />
        ))}
        <Squircle radius={14} fill={c.card} style={styles.more}>
          <Text variant="caption" tone="ink2">
            +2
          </Text>
        </Squircle>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  center: { alignItems: "center" },
  stage: { width: SIZE, height: SIZE, alignItems: "center", justifyContent: "center", marginBottom: space.m },
  legend: { flexDirection: "row", alignItems: "center", gap: space.s },
  more: { width: 40, height: 40, alignItems: "center", justifyContent: "center" },
});
