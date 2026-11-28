import { fixed, hero, radii, space } from "@trace/ui-tokens";
import { useEffect } from "react";
import { StyleSheet, View } from "react-native";
import Animated, {
  Easing,
  type SharedValue,
  useAnimatedProps,
  useReducedMotion,
  useSharedValue,
  withRepeat,
  withTiming,
} from "react-native-reanimated";
import Svg, { Circle } from "react-native-svg";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { moneyText } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";

const AnimatedCircle = Animated.createAnimatedComponent(Circle);
const SIZE = 250;
const BARS = [0.4, 0.65, 0.3, 0.8, 1, 0.55];
const TALLEST = 4;

function Ring({ t, index }: { t: SharedValue<number>; index: number }) {
  const props = useAnimatedProps(() => {
    const p = (t.value + index / 3) % 1;
    return { r: 70 + p * 55, strokeOpacity: (1 - p) * 0.4 };
  });
  return <AnimatedCircle cx={SIZE / 2} cy={SIZE / 2} fill="none" stroke={fixed.glowEmber} strokeWidth={1.5} animatedProps={props} />;
}

/**
 * The picture above the form on the "sheet" sign-in look (direction D): a
 * tilted graphite "spent this month" card with ember rings pulsing out behind
 * it. Rings hold still under reduce motion.
 */
export function AuthVisual({ compact = false }: { compact?: boolean }) {
  const reduced = useReducedMotion();
  const t = useSharedValue(0);
  useEffect(() => {
    if (!reduced) t.value = withRepeat(withTiming(1, { duration: 3600, easing: Easing.linear }), -1);
  }, [reduced, t]);

  return (
    <View style={[styles.stage, compact && styles.compact]} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
      <Svg width={SIZE} height={SIZE} style={styles.rings}>
        {[0, 1, 2].map((i) => (
          <Ring key={i} t={t} index={i} />
        ))}
      </Svg>
      <Squircle radius={radii.lg} fill={hero.gradient[0]} stroke={withAlpha(fixed.white, 0.08)} strokeWidth={1} style={styles.card}>
        <Text variant="caption" style={{ color: hero.ink2 }}>
          Spent this month
        </Text>
        <Text style={[moneyText(30), { color: hero.ink, marginTop: 2 }]}>₹23,450</Text>
        <View style={styles.bars}>
          {BARS.map((h, i) => (
            <View
              key={i}
              style={[styles.bar, { height: `${h * 100}%`, backgroundColor: i === TALLEST ? fixed.glowEmber : withAlpha(fixed.white, 0.18) }]}
            />
          ))}
        </View>
      </Squircle>
    </View>
  );
}

const styles = StyleSheet.create({
  stage: { height: SIZE, alignItems: "center", justifyContent: "center" },
  compact: { height: 190, transform: [{ scale: 0.82 }] },
  rings: { position: "absolute" },
  card: {
    width: 210,
    padding: space.gutter,
    transform: [{ rotate: "-4deg" }],
    shadowColor: fixed.nearBlack,
    shadowOpacity: 0.25,
    shadowRadius: 30,
    shadowOffset: { width: 0, height: 18 },
    elevation: 14,
  },
  bars: { flexDirection: "row", alignItems: "flex-end", gap: 5, height: 40, marginTop: space.m },
  bar: { flex: 1, borderRadius: 4 },
});
