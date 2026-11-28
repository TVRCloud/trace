import { NET_WORTH_PART_LABELS, NET_WORTH_RANGES, type NetWorth, type NetWorthPart, type NetWorthRange } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { fixed, hero, radii, rowColors, space } from "@trace/ui-tokens";
import { TrendingDown, TrendingUp } from "lucide-react-native";
import { useState } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import { HeroCard } from "@/components/brand/hero-card";
import { Text } from "@/components/ui/text";
import { Haptics } from "@/lib/haptics";
import { moneyText } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { useCountUp } from "../hooks/use-count-up";
import { useNetWorthTrend } from "../hooks/use-net-worth-trend";
import { Sparkline } from "./sparkline";

const PART_COLORS: Record<NetWorthPart, string> = {
  cash: rowColors.blue,
  savings: rowColors.teal,
  investments: rowColors.yellow,
  other: rowColors.graphite,
  owed: rowColors.red,
};
const RANGE_WORDS: Record<NetWorthRange, string> = { "1M": "a month ago", "3M": "3 months ago", "1Y": "a year ago", All: "the start" };
const RANGES = Object.keys(NET_WORTH_RANGES) as NetWorthRange[];

/**
 * The Accounts hero (old AccountsHero): net worth counting up, the change
 * over the picked range in words, a small trend line, the range switch, and a
 * thin bar of what the figure is made of with a legend carrying every amount.
 */
export function AccountsHero({ worth }: { worth: NetWorth }) {
  const [range, setRange] = useState<NetWorthRange>("1M");
  const trend = useNetWorthTrend(worth.total, range);
  const shown = useCountUp(worth.total);
  const parts = (Object.keys(NET_WORTH_PART_LABELS) as NetWorthPart[]).filter((p) => worth.parts[p] > 0);
  const whole = parts.reduce((s, p) => s + worth.parts[p], 0) || 1;
  const up = trend.change > 0;
  const changeWords =
    trend.change === 0
      ? `No change since ${RANGE_WORDS[range]}`
      : `${formatMoney(Math.abs(trend.change), { whole: true })} ${up ? "more" : "less"} than ${RANGE_WORDS[range]}`;
  const Trend = up ? TrendingUp : TrendingDown;

  return (
    <HeroCard padding={space.l}>
      <View accessible accessibilityLabel={`Net worth ${formatMoney(worth.total, { whole: true })}. ${changeWords}`}>
        <Text variant="footnote" style={{ color: hero.ink2 }}>
          Net worth
        </Text>
        <Text style={[moneyText(40), { color: hero.ink, marginTop: space.xs }]} numberOfLines={1} adjustsFontSizeToFit>
          {formatMoney(shown, { whole: true })}
        </Text>
        <View style={styles.change}>
          {trend.change !== 0 ? <Trend size={16} color={fixed.glowGold} /> : null}
          <Text variant="footnote" style={{ color: trend.change === 0 ? hero.ink2 : fixed.glowGold, flexShrink: 1 }}>
            {changeWords}
          </Text>
        </View>
      </View>

      <View style={{ marginTop: space.m, opacity: trend.loading ? 0.5 : 1 }}>
        <Sparkline values={trend.values} color={hero.ink} />
      </View>

      <View accessibilityRole="radiogroup" style={[styles.pills, { backgroundColor: withAlpha(fixed.white, 0.08) }]}>
        {RANGES.map((r) => {
          const active = r === range;
          return (
            <Pressable
              key={r}
              accessibilityRole="radio"
              accessibilityState={{ checked: active }}
              onPress={() => {
                Haptics.select();
                setRange(r);
              }}
              style={[styles.pill, active && { backgroundColor: hero.ink }]}
            >
              <Text variant="footnote" style={{ color: active ? hero.gradient[1] : hero.ink2, fontFamily: "Inter-SemiBold" }}>
                {r}
              </Text>
            </Pressable>
          );
        })}
      </View>

      {parts.length ? (
        <>
          <View style={styles.bar} importantForAccessibility="no-hide-descendants">
            {parts.map((p) => (
              <View key={p} style={{ flex: worth.parts[p] / whole, backgroundColor: PART_COLORS[p] }} />
            ))}
          </View>
          <View style={styles.legend}>
            {parts.map((p) => (
              <View key={p} style={styles.legendItem}>
                <View style={[styles.dot, { backgroundColor: PART_COLORS[p] }]} />
                <Text variant="caption" style={{ color: hero.ink2 }}>
                  {NET_WORTH_PART_LABELS[p]}{" "}
                  <Text variant="caption" style={{ color: hero.ink }}>
                    {formatMoney(worth.parts[p], { whole: true })}
                  </Text>
                </Text>
              </View>
            ))}
          </View>
        </>
      ) : null}
    </HeroCard>
  );
}

const styles = StyleSheet.create({
  change: { flexDirection: "row", alignItems: "center", gap: space.xs, marginTop: space.xs },
  pills: { flexDirection: "row", borderRadius: radii.pill, padding: 3, marginTop: space.m },
  pill: { flex: 1, minHeight: 36, borderRadius: radii.pill, alignItems: "center", justifyContent: "center" },
  bar: { flexDirection: "row", height: 6, gap: 2, borderRadius: 3, overflow: "hidden", marginTop: space.l },
  legend: { flexDirection: "row", flexWrap: "wrap", columnGap: space.gutter, rowGap: space.xs, marginTop: space.m },
  legendItem: { flexDirection: "row", alignItems: "center", gap: space.xs + 2 },
  dot: { width: 8, height: 8, borderRadius: 4 },
});
