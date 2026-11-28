import { formatMoney } from "@trace/shared/money";
import { type Overview, comparisonText } from "@trace/shared/overview";
import { fixed, hero, radii, space } from "@trace/ui-tokens";
import { TrendingDown, TrendingUp } from "lucide-react-native";
import { useRef, useState } from "react";
import { type GestureResponderEvent, type LayoutChangeEvent, Pressable, StyleSheet, View } from "react-native";
import { HeroCard } from "@/components/brand/hero-card";
import { Text } from "@/components/ui/text";
import { Haptics } from "@/lib/haptics";
import { moneyText } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { usePeriodChoice } from "../hooks/use-period-choice";

const LETTERS = ["S", "M", "T", "W", "T", "F", "S"];
const SHORT_DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const SHORT_MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const dayName = (date: string) => {
  const d = new Date(`${date}T00:00:00Z`);
  return `${SHORT_DAYS[d.getUTCDay()]} ${d.getUTCDate()} ${SHORT_MONTHS[d.getUTCMonth()]}`;
};

/**
 * The Overview hero (old OverviewHero): spent this week or month with the
 * switch, the comparison in words, 92-tall day bars you can scrub (a tick per
 * new bar, "Sat 28 Nov: ₹X spent"), then Came in, A usual day and Balance.
 */
export function OverviewHero({ overview, balance }: { overview: Overview; balance: number }) {
  const [period, setPeriod] = usePeriodChoice();
  const [picked, setPicked] = useState<number | null>(null);
  const width = useRef(0);
  const p = period === "week" ? overview.week : overview.month;
  const max = Math.max(1, ...p.days.map((d) => d.spent));
  const less = p.spent < p.previousSpent;
  const caption = comparisonText(p, period, (x) => formatMoney(x, { whole: true }));
  const pickedDay = picked === null ? undefined : p.days[picked];

  const scrub = (e: GestureResponderEvent) => {
    if (!width.current) return;
    const i = Math.max(0, Math.min(p.days.length - 1, Math.floor((e.nativeEvent.locationX / width.current) * p.days.length)));
    if (i !== picked) {
      Haptics.select();
      setPicked(i);
    }
  };

  return (
    <HeroCard padding={space.l}>
      <View style={styles.top}>
        <Text variant="footnote" style={{ color: hero.ink2 }}>
          {period === "week" ? "Spent this week" : "Spent this month"}
        </Text>
        <View accessibilityRole="radiogroup" style={[styles.switch, { backgroundColor: withAlpha(fixed.white, 0.08) }]}>
          {(["week", "month"] as const).map((x) => (
            <Pressable
              key={x}
              accessibilityRole="radio"
              accessibilityState={{ checked: period === x }}
              onPress={() => {
                Haptics.select();
                setPicked(null);
                setPeriod(x);
              }}
              style={[styles.option, period === x && { backgroundColor: hero.ink }]}
            >
              <Text variant="caption" style={{ color: period === x ? hero.gradient[1] : hero.ink2, fontFamily: "Inter-SemiBold" }}>
                {x === "week" ? "Week" : "Month"}
              </Text>
            </Pressable>
          ))}
        </View>
      </View>
      <Text style={[moneyText(52), { color: hero.ink, marginTop: space.s }]} numberOfLines={1} adjustsFontSizeToFit>
        {formatMoney(p.spent, { whole: true })}
      </Text>
      <View style={styles.caption} accessibilityLiveRegion="polite">
        {!pickedDay && p.spent !== p.previousSpent && (p.spent || p.previousSpent) ? (
          less ? <TrendingDown size={16} color={fixed.glowGold} /> : <TrendingUp size={16} color={hero.ink2} />
        ) : null}
        <Text variant="footnote" style={{ color: pickedDay ? hero.ink : less ? fixed.glowGold : hero.ink2, flexShrink: 1 }}>
          {pickedDay ? `${dayName(pickedDay.date)}: ${formatMoney(pickedDay.spent, { whole: true })} spent` : caption}
        </Text>
      </View>

      <View
        accessible
        accessibilityLabel={`Daily spending, ${p.days.length} days. Touch and drag to hear each day.`}
        onLayout={(e: LayoutChangeEvent) => (width.current = e.nativeEvent.layout.width)}
        onStartShouldSetResponder={() => true}
        onMoveShouldSetResponder={() => true}
        onResponderGrant={scrub}
        onResponderMove={scrub}
        onResponderRelease={() => setPicked(null)}
        onResponderTerminate={() => setPicked(null)}
        style={styles.bars}
      >
        {p.days.map((d, i) => {
          const isToday = d.date === overview.today;
          const day = Number(d.date.slice(8));
          const label = period === "week" ? LETTERS[new Date(`${d.date}T00:00:00Z`).getUTCDay()] : [1, 8, 15, 22, 29].includes(day) ? String(day) : "";
          const fill = isToday ? hero.ink : picked === i ? withAlpha(fixed.white, 0.45) : withAlpha(fixed.white, 0.16);
          return (
            <View key={d.date} style={styles.barCol} pointerEvents="none">
              <View style={styles.barTrack}>
                <View style={{ height: d.future ? 4 : `${Math.max(4, (d.spent / max) * 100)}%`, backgroundColor: fill, borderRadius: 3 }} />
              </View>
              <Text variant="caption2" style={{ color: isToday ? hero.ink : withAlpha(hero.ink2, 0.7) }}>
                {label}
              </Text>
            </View>
          );
        })}
      </View>

      <View style={[styles.stats, { borderTopColor: withAlpha(fixed.white, 0.1) }]}>
        {[
          ["Came in", p.income],
          ["A usual day", overview.month.usualDay],
          ["Balance", balance],
        ].map(([label, value]) => (
          <View key={label as string} style={styles.stat}>
            <Text variant="caption" style={{ color: hero.ink2 }}>
              {label}
            </Text>
            <Text style={[moneyText(16, 600), { color: hero.ink }]} numberOfLines={1} adjustsFontSizeToFit>
              {formatMoney(value as number, { whole: true })}
            </Text>
          </View>
        ))}
      </View>
    </HeroCard>
  );
}

const styles = StyleSheet.create({
  top: { flexDirection: "row", alignItems: "center", justifyContent: "space-between" },
  switch: { flexDirection: "row", borderRadius: radii.pill, padding: 2 },
  option: { minHeight: 32, paddingHorizontal: space.m, borderRadius: radii.pill, justifyContent: "center" },
  caption: { flexDirection: "row", alignItems: "center", gap: space.xs, marginTop: space.xs },
  bars: { flexDirection: "row", height: 92 + 18, gap: 3, marginTop: space.l },
  barCol: { flex: 1, alignItems: "center", gap: 4 },
  barTrack: { flex: 1, width: "100%", justifyContent: "flex-end" },
  stats: { flexDirection: "row", gap: space.m, marginTop: space.l, paddingTop: space.m, borderTopWidth: StyleSheet.hairlineWidth },
  stat: { flex: 1, gap: 2 },
});
