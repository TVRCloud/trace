import { NET_WORTH_PART_LABELS, NET_WORTH_RANGES, type NetWorth, type NetWorthPart, type NetWorthRange } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { rowColors, space } from "@trace/ui-tokens";
import { ChevronRight, Minus, TrendingDown, TrendingUp } from "lucide-react-native";
import { useState } from "react";
import { StyleSheet, View } from "react-native";
import { HeroCard } from "@/components/brand/hero-card";
import { Text } from "@/components/ui/text";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { useTheme } from "@/hooks/use-theme";
import { moneyText, textStyle } from "@/theme/typography";
import { useCountUp } from "../hooks/use-count-up";
import { useNetWorthTrend } from "../hooks/use-net-worth-trend";
import { Sparkline } from "./sparkline";

const RANGE_WORDS: Record<NetWorthRange, string> = { "1M": "a month ago", "3M": "3 months ago", "1Y": "a year ago", All: "the start" };
const RANGES = Object.keys(NET_WORTH_RANGES) as NetWorthRange[];

/**
 * The Accounts hero (old AccountsHero): net worth counting up, the change
 * over the picked range in words, a small trend line, the range switch, and a
 * thin bar of what the figure is made of with a legend carrying every amount.
 */
export function AccountsHero({ worth }: { worth: NetWorth }) {
  return (
    <HeroCard>
      <Body worth={worth} />
    </HeroCard>
  );
}

function Body({ worth }: { worth: NetWorth }) {
  const { c } = useTheme(); // dark: inside the hero
  const [range, setRange] = useState<NetWorthRange>("1M");
  const trend = useNetWorthTrend(worth.total, range);
  const shown = useCountUp(worth.total);
  const parts = (Object.keys(NET_WORTH_PART_LABELS) as NetWorthPart[]).filter((p) => worth.parts[p] > 0);
  const whole = parts.reduce((s, p) => s + worth.parts[p], 0) || 1;
  const up = trend.change > 0;
  const flat = trend.change === 0;
  const changeWords = flat ? `No change since ${RANGE_WORDS[range]}` : `${formatMoney(Math.abs(trend.change), { whole: true })} ${up ? "more" : "less"} than ${RANGE_WORDS[range]}`;
  const Trend = flat ? Minus : up ? TrendingUp : TrendingDown;
  const changeColor = flat ? c.ink2 : up ? c.income : c.expense;
  const partColor: Record<NetWorthPart, string> = { cash: c.hero, savings: rowColors.teal, investments: c.income, other: c.ink3, owed: c.expense };

  return (
    <View style={{ opacity: trend.loading ? 0.6 : 1 }}>
      <View accessible accessibilityLabel={`Net worth ${formatMoney(worth.total, { whole: true })}. ${changeWords}`}>
        <View style={styles.head}>
          <Text style={[textStyle("subhead"), { color: c.ink2 }]}>Net worth</Text>
          <ChevronRight size={18} color={c.ink3} />
        </View>
        <Text style={[moneyText(48), { color: worth.total < 0 ? c.expense : c.ink, marginTop: space.s }]} numberOfLines={1} adjustsFontSizeToFit>
          {formatMoney(shown, { whole: true })}
        </Text>
        <View style={styles.change}>
          <Trend size={16} color={changeColor} />
          <Text style={[textStyle("bodySm"), { color: changeColor, fontFamily: "Inter-SemiBold", flexShrink: 1 }]}>{changeWords}</Text>
        </View>
      </View>
      <View style={{ marginTop: space.m }}>
        <Sparkline values={trend.values} color={c.hero} />
      </View>
      <View style={{ marginTop: space.m }}>
        <SegmentedControl options={RANGES.map((r) => ({ value: r, label: r }))} value={range} onChange={setRange} />
      </View>
      {parts.length ? (
        <>
          <View style={styles.bar} importantForAccessibility="no-hide-descendants">
            {parts.map((p) => (
              <View key={p} style={{ flex: worth.parts[p] / whole, minWidth: 6, height: 8, borderRadius: 4, backgroundColor: partColor[p] }} />
            ))}
          </View>
          <View style={styles.legend}>
            {parts.map((p) => (
              <View key={p} style={styles.legendItem}>
                <View style={[styles.dot, { backgroundColor: partColor[p] }]} />
                <View style={styles.flex}>
                  <Text variant="footnote" tone="ink2" numberOfLines={1}>
                    {NET_WORTH_PART_LABELS[p]}
                  </Text>
                  <Text style={[moneyText(15, 600), { color: c.ink }]}>{formatMoney(worth.parts[p], { whole: true })}</Text>
                </View>
              </View>
            ))}
          </View>
        </>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  head: { flexDirection: "row", alignItems: "center", gap: 4 },
  change: { flexDirection: "row", alignItems: "flex-start", gap: 6, marginTop: space.xs },
  bar: { flexDirection: "row", gap: 3, marginTop: space.l },
  legend: { flexDirection: "row", flexWrap: "wrap", rowGap: space.s, marginTop: space.m },
  legendItem: { width: "50%", flexDirection: "row", gap: space.s, paddingRight: space.m },
  dot: { width: 8, height: 8, borderRadius: 4, marginTop: 5 },
  flex: { flex: 1 },
});
