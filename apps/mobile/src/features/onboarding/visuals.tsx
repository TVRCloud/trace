import { colors, fixed, hero, radii, rowColors, space } from "@trace/ui-tokens";
import { ArrowDown, KeyRound, Landmark, Lock, MessageSquareText, ShieldCheck } from "lucide-react-native";
import { useEffect } from "react";
import { StyleSheet, View } from "react-native";
import Animated, {
  Easing,
  type SharedValue,
  interpolateColor,
  useAnimatedProps,
  useAnimatedStyle,
  useDerivedValue,
  useReducedMotion,
  useSharedValue,
  withRepeat,
  withTiming,
} from "react-native-reanimated";
import Svg, { Circle, Path } from "react-native-svg";
import { CategoryTile, categoryStyle } from "@/components/category-tile";
import { HeroCard } from "@/components/hero-card";
import { Text } from "@/components/text";
import { moneyText, textStyle, useTheme, withAlpha } from "@/theme";

// The tour's three visuals (original onboarding_screen.dart: _CaptureVisual,
// _PrivacyVisual, _InsightVisual). Drawn at phone width; loops hold their
// final frame under "reduce motion".

const AnimatedCircle = Animated.createAnimatedComponent(Circle);
const AnimatedPath = Animated.createAnimatedComponent(Path);

/** A 0..1 value looping forever (holds 1 under reduce motion). */
function useLoop(duration: number): SharedValue<number> {
  const reduced = useReducedMotion();
  const t = useSharedValue(reduced ? 1 : 0);
  useEffect(() => {
    if (!reduced) t.value = withRepeat(withTiming(1, { duration, easing: Easing.linear }), -1, false);
  }, [duration, reduced, t]);
  return t;
}

const clamp01 = (x: number) => {
  "worklet";
  return Math.min(1, Math.max(0, x));
};

/** Page 1: a bank text on top, the clean ledger row it becomes below, with a pulse travelling between them. */
export function CaptureVisual() {
  const { c, dark } = useTheme();
  const v = useLoop(3600);
  // 0..0.35 text visible alone, then the pulse, then the row lights up.
  const pulse = useDerivedValue(() => clamp01((v.value - 0.3) / 0.35));
  const row = useDerivedValue(() => Easing.out(Easing.cubic)(clamp01((v.value - 0.55) / 0.2)));
  const highlight = useAnimatedStyle(() => ({ color: interpolateColor(pulse.value, [0, 1], [c.ink, c.primary]) }));
  const arrow = useAnimatedStyle(() => {
    const fadeOut = clamp01((v.value - 0.92) / 0.08);
    return {
      opacity: (1 - fadeOut) * (pulse.value > 0 ? 1 : 0.35),
      transform: [{ translateY: (pulse.value - 0.5) * 18 }],
    };
  });
  const ledger = useAnimatedStyle(() => ({ opacity: 0.25 + 0.75 * row.value, transform: [{ scale: 0.97 + 0.03 * row.value }] }));
  const body = textStyle("bodySm", { leading: 1.35 });

  return (
    <View>
      <View style={[styles.sms, { backgroundColor: c.card }, !dark && styles.shadowLg]}>
        <View style={styles.smsHead}>
          <View style={[styles.smsIcon, { backgroundColor: rowColors.green }]}>
            <MessageSquareText size={16} color={fixed.white} />
          </View>
          <Text variant="caption" style={{ fontFamily: "Inter-SemiBold" }}>
            VM-HDFCBK
          </Text>
          <View style={{ flex: 1 }} />
          <Text variant="footnote" tone="ink3">
            now
          </Text>
        </View>
        <Text style={[body, { color: c.ink, marginTop: 10 }]}>
          Rs <Animated.Text style={[body, styles.bold, highlight]}>349.00</Animated.Text> debited from A/c XX1234 to VPA{" "}
          <Animated.Text style={[body, styles.bold, highlight]}>swiggy@icici</Animated.Text>. UPI Ref 426912345678
        </Text>
      </View>
      <View style={styles.arrowRow}>
        <Animated.View style={arrow}>
          <ArrowDown size={30} color={c.hero} strokeWidth={2.4} />
        </Animated.View>
      </View>
      {/* The same payment, written into the ledger: the one hero card of the tour. */}
      <Animated.View style={ledger}>
        <HeroCard padding={space.gutter} style={{ paddingLeft: space.l + 4 }}>
          <View style={styles.ledgerRow}>
            <CategoryTile category="food" size={46} />
            <View style={{ flex: 1 }}>
              <Text variant="headline" style={{ color: hero.ink }}>
                Swiggy
              </Text>
              <Text variant="footnote" style={{ color: hero.ink2, marginTop: 2 }}>
                Food, added just now
              </Text>
            </View>
            <Text style={[moneyText(17), { color: colors.dark.expense }]}>−₹349.00</Text>
          </View>
        </HeroCard>
      </Animated.View>
    </View>
  );
}

function Ring({ t, index, color }: { t: SharedValue<number>; index: number; color: string }) {
  const props = useAnimatedProps(() => {
    const p = (t.value + index / 3) % 1;
    return { r: 52 + p * 58, strokeOpacity: (1 - p) * 0.35 };
  });
  return <AnimatedCircle cx={110} cy={110} fill="none" stroke={color} strokeWidth={1.5} animatedProps={props} />;
}

/** Page 2: a lock at the centre of slowly pulsing rings, with the three guarantees as chips. */
export function PrivacyVisual() {
  const { c } = useTheme();
  const t = useLoop(3200);
  const chip = (Icon: typeof Lock, label: string) => (
    <View style={[styles.chip, { backgroundColor: c.card }]}>
      <Icon size={18} color={c.income} />
      <Text style={[textStyle("caption", { size: 14 }), { fontFamily: "Inter-SemiBold", color: c.ink }]}>{label}</Text>
    </View>
  );
  return (
    <View style={{ alignItems: "center" }}>
      <View style={{ width: 220, height: 220, alignItems: "center", justifyContent: "center" }}>
        <Svg width={220} height={220} style={StyleSheet.absoluteFill}>
          {[0, 1, 2].map((i) => (
            <Ring key={i} t={t} index={i} color={c.hero} />
          ))}
        </Svg>
        <View style={styles.lockTile}>
          <Lock size={46} color={fixed.glowEmber} strokeWidth={2.2} />
        </View>
      </View>
      <View style={{ height: space.s }} />
      <View style={styles.chips}>
        {chip(KeyRound, "OTPs never kept")}
        {chip(ShieldCheck, "Encrypted on-device")}
        {chip(Landmark, "Bank senders only")}
      </View>
    </View>
  );
}

const DONUT = [
  ["groceries", 0.35],
  ["shopping", 0.27],
  ["food", 0.19],
  ["transport", 0.12],
  ["entertainment", 0.07],
] as const;

function arcPath(cx: number, cy: number, r: number, start: number, sweep: number): string {
  "worklet";
  const x1 = cx + r * Math.cos(start);
  const y1 = cy + r * Math.sin(start);
  const x2 = cx + r * Math.cos(start + sweep);
  const y2 = cy + r * Math.sin(start + sweep);
  return `M ${x1} ${y1} A ${r} ${r} 0 ${sweep > Math.PI ? 1 : 0} 1 ${x2} ${y2}`;
}

function Slice({ progress, index, color }: { progress: SharedValue<number>; index: number; color: string }) {
  const size = 230;
  const stroke = 26;
  const r = (size - stroke) / 2;
  const gap = 0.05;
  const props = useAnimatedProps(() => {
    let start = -Math.PI / 2;
    for (let i = 0; i < index; i++) start += DONUT[i]![1] * Math.PI * 2;
    let usedBefore = 0;
    for (let i = 0; i < index; i++) usedBefore += DONUT[i]![1] * Math.PI * 2;
    const full = DONUT[index]![1] * Math.PI * 2;
    const total = Math.PI * 2 * progress.value;
    const sweep = Math.min(full, Math.max(0, total - usedBefore)) - gap;
    return { d: sweep > 0 ? arcPath(size / 2, size / 2, r, start + gap / 2, sweep) : "M 0 0", strokeOpacity: sweep > 0 ? 1 : 0 };
  });
  return <AnimatedPath fill="none" stroke={color} strokeWidth={stroke} animatedProps={props} />;
}

/** Page 3: a donut that fills in category by category, with its legend. */
export function InsightVisual() {
  const { c } = useTheme();
  const reduced = useReducedMotion();
  const progress = useSharedValue(reduced ? 1 : 0);
  useEffect(() => {
    if (!reduced) progress.value = withTiming(1, { duration: 1400, easing: Easing.out(Easing.cubic) });
  }, [progress, reduced]);

  return (
    <View style={{ alignItems: "center" }}>
      <View style={{ width: 230, height: 230, alignItems: "center", justifyContent: "center" }}>
        <Svg width={230} height={230} style={StyleSheet.absoluteFill}>
          <Circle cx={115} cy={115} r={(230 - 26) / 2} fill="none" stroke={c.card2} strokeWidth={26} />
          {DONUT.map(([cat], i) => (
            <Slice key={cat} progress={progress} index={i} color={categoryStyle(cat).color} />
          ))}
        </Svg>
        <Text variant="footnote" tone="ink3">
          This month
        </Text>
        <Text style={[moneyText(30), { color: c.ink, marginTop: 2 }]}>₹23,450</Text>
      </View>
      <View style={{ height: space.m }} />
      <View style={styles.legend}>
        {["groceries", "shopping", "food"].map((cat) => (
          <CategoryTile key={cat} category={cat} size={40} />
        ))}
        <View style={[styles.more, { backgroundColor: c.card }]}>
          <Text variant="caption" tone="ink2">
            +2
          </Text>
        </View>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  sms: { borderRadius: radii.lg, padding: space.gutter, transform: [{ rotate: "-1.7deg" }] },
  shadowLg: { shadowColor: fixed.nearBlack, shadowOpacity: 0.14, shadowRadius: 18, shadowOffset: { width: 0, height: 14 }, elevation: 10 },
  smsHead: { flexDirection: "row", alignItems: "center", gap: 8 },
  smsIcon: { width: 26, height: 26, borderRadius: 7, alignItems: "center", justifyContent: "center" },
  bold: { fontFamily: "Inter-Bold" },
  arrowRow: { height: 64, alignItems: "center", justifyContent: "center" },
  ledgerRow: { flexDirection: "row", alignItems: "center", gap: space.m },
  chip: { flexDirection: "row", alignItems: "center", gap: 8, paddingLeft: 12, paddingRight: 16, paddingVertical: 9, borderRadius: radii.pill },
  chips: { flexDirection: "row", flexWrap: "wrap", justifyContent: "center", gap: 8 },
  lockTile: {
    width: 96,
    height: 96,
    borderRadius: 30,
    backgroundColor: hero.gradient[0],
    alignItems: "center",
    justifyContent: "center",
    shadowColor: withAlpha(fixed.glowEmber, 1),
    shadowOpacity: 0.28,
    shadowRadius: 28,
    shadowOffset: { width: 0, height: 12 },
    elevation: 12,
  },
  legend: { flexDirection: "row", alignItems: "center", gap: space.s },
  more: { width: 40, height: 40, borderRadius: 14, alignItems: "center", justifyContent: "center" },
});

