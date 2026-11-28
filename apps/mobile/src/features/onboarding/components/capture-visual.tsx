import { colors, fixed, hero, radii, rowColors, space } from "@trace/ui-tokens";
import { ArrowDown, MessageSquareText } from "lucide-react-native";
import { StyleSheet, View } from "react-native";
import Animated, { Easing, interpolateColor, useAnimatedStyle, useDerivedValue } from "react-native-reanimated";
import { CategoryTile } from "@/components/brand/category-tile";
import { HeroCard } from "@/components/brand/hero-card";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { moneyText, textStyle } from "@/theme/typography";
import { useLoop } from "../hooks/use-loop";
import { clamp01 } from "../utils/geometry";

/** Tour page 1: a bank text on top, the clean ledger row it becomes below, with a pulse travelling between them. */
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
      <View style={[styles.sms, { backgroundColor: c.card }, !dark && styles.shadow]}>
        <View style={styles.smsHead}>
          <View style={[styles.smsIcon, { backgroundColor: rowColors.green }]}>
            <MessageSquareText size={16} color={fixed.white} />
          </View>
          <Text variant="caption" style={styles.sender}>
            VM-HDFCBK
          </Text>
          <View style={styles.spacer} />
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
            <View style={styles.spacer}>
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

const styles = StyleSheet.create({
  sms: { borderRadius: radii.lg, padding: space.gutter, transform: [{ rotate: "-1.7deg" }] },
  shadow: { shadowColor: fixed.nearBlack, shadowOpacity: 0.14, shadowRadius: 18, shadowOffset: { width: 0, height: 14 }, elevation: 10 },
  smsHead: { flexDirection: "row", alignItems: "center", gap: 8 },
  smsIcon: { width: 26, height: 26, borderRadius: 7, alignItems: "center", justifyContent: "center" },
  sender: { fontFamily: "Inter-SemiBold" },
  bold: { fontFamily: "Inter-Bold" },
  spacer: { flex: 1 },
  arrowRow: { height: 64, alignItems: "center", justifyContent: "center" },
  ledgerRow: { flexDirection: "row", alignItems: "center", gap: space.m },
});
