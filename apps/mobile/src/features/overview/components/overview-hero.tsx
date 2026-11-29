import { formatMoney } from "@trace/shared/money";
import { type Overview, comparisonText } from "@trace/shared/overview";
import { space } from "@trace/ui-tokens";
import { Eye, EyeOff, TrendingDown, TrendingUp } from "lucide-react-native";
import { useState } from "react";
import { type GestureResponderEvent, type LayoutChangeEvent, Pressable, StyleSheet, View } from "react-native";
import { HeroCard } from "@/components/brand/hero-card";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { moneyText, textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { useHideAmounts } from "../hooks/use-hide-amounts";
import { usePeriodChoice } from "../hooks/use-period-choice";

const LETTERS = ["S", "M", "T", "W", "T", "F", "S"];
const SHORT_DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const SHORT_MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const dayName = (date: string) => {
  const d = new Date(`${date}T00:00:00Z`);
  return `${SHORT_DAYS[d.getUTCDay()]} ${d.getUTCDate()} ${SHORT_MONTHS[d.getUTCMonth()]}`;
};
const BARS_H = 92;

/** The Overview hero (old OverviewHero), measured from the old app. */
export function OverviewHero({ overview, balance }: { overview: Overview; balance: number }) {
  return (
    <HeroCard>
      <Body overview={overview} balance={balance} />
    </HeroCard>
  );
}

function Body({ overview, balance }: { overview: Overview; balance: number }) {
  const { c } = useTheme(); // dark: the hero always uses the dark colours
  const [period, setPeriod] = usePeriodChoice();
  const [hidden, toggleHidden] = useHideAmounts();
  const [picked, setPicked] = useState<number | null>(null);
  const [chartW, setChartW] = useState(0);
  const p = period === "week" ? overview.week : overview.month;
  const max = Math.max(1, ...p.days.map((d) => d.spent));
  const less = p.spent < p.previousSpent;
  const money = (x: number) => (hidden ? "••••" : formatMoney(x, { whole: true }));
  const pickedDay = picked === null ? undefined : p.days[picked];
  const caption = pickedDay ? `${dayName(pickedDay.date)}: ${money(pickedDay.spent)} spent` : hidden ? "Amounts hidden" : comparisonText(p, period, (x) => formatMoney(x, { whole: true }));
  const gap = period === "week" ? 14 : 3;
  const n = p.days.length;
  const slot = chartW / n;
  const barW = Math.max(3, Math.min(40, slot - gap));
  const ink = c.ink.slice(0, 7);

  const scrub = (e: GestureResponderEvent) => {
    if (!chartW) return;
    const i = Math.max(0, Math.min(n - 1, Math.floor((e.nativeEvent.locationX / chartW) * n)));
    if (i !== picked) {
      Haptics.select();
      setPicked(i);
    }
  };

  return (
    <View>
      <View style={styles.header}>
        <Text style={[textStyle("subhead"), { color: c.ink2, flex: 1 }]}>{period === "week" ? "Spent this week" : "Spent this month"}</Text>
        <View style={styles.pills}>
          <SegmentedControl
            options={[
              { value: "week", label: "Week" },
              { value: "month", label: "Month" },
            ]}
            value={period}
            onChange={(v) => {
              setPicked(null);
              setPeriod(v);
            }}
          />
        </View>
      </View>

      <View style={styles.figureRow}>
        <Text style={[moneyText(52), { color: c.ink, flex: 1 }]} numberOfLines={1} adjustsFontSizeToFit accessibilityLabel={hidden ? "Amount hidden" : undefined}>
          {money(p.spent)}
        </Text>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={hidden ? "Show amounts" : "Hide amounts"}
          onPress={() => {
            Haptics.select();
            toggleHidden();
          }}
          style={[styles.eye, { backgroundColor: withAlpha(ink, 0.1) }]}
        >
          {hidden ? <EyeOff size={20} color={c.ink} /> : <Eye size={20} color={c.ink} />}
        </Pressable>
      </View>

      <View style={styles.caption} accessibilityLiveRegion="polite">
        {!pickedDay && !hidden && p.spent !== p.previousSpent && (p.spent || p.previousSpent) ? (
          less ? <TrendingDown size={16} color={c.income} /> : <TrendingUp size={16} color={c.expense} />
        ) : null}
        <Text style={[textStyle("bodySm"), { color: pickedDay ? c.ink : c.ink2, fontFamily: pickedDay ? "Inter-SemiBold" : undefined, flexShrink: 1 }]}>{caption}</Text>
      </View>

      <View
        accessible
        accessibilityLabel="Daily spending. Touch and drag to hear each day."
        onLayout={(e: LayoutChangeEvent) => setChartW(e.nativeEvent.layout.width)}
        onStartShouldSetResponder={() => true}
        onMoveShouldSetResponder={() => true}
        onResponderGrant={scrub}
        onResponderMove={scrub}
        onResponderRelease={() => setPicked(null)}
        onResponderTerminate={() => setPicked(null)}
        style={styles.chart}
      >
        <View style={[styles.bars, { borderBottomColor: withAlpha(ink, 0.14) }]}>
          {p.days.map((d, i) => {
            const isToday = d.date === overview.today;
            const lit = picked === null ? isToday : picked === i;
            const stub = d.future || d.spent === 0;
            const color = lit ? c.hero : stub ? withAlpha(ink, 0.14) : picked === null ? withAlpha(ink, 0.5) : withAlpha(ink, 0.14);
            const h = stub ? 3 : Math.max(4, (d.spent / max) * (BARS_H - 4));
            return (
              <View key={d.date} style={styles.slot} pointerEvents="none">
                <View style={{ width: slot ? barW : 3, height: h, backgroundColor: color, borderTopLeftRadius: Math.min(4, barW / 2), borderTopRightRadius: Math.min(4, barW / 2) }} />
              </View>
            );
          })}
        </View>
        <View style={styles.labels} pointerEvents="none">
          {p.days.map((d, i) => {
            const isToday = d.date === overview.today;
            const day = Number(d.date.slice(8));
            const label = period === "week" ? LETTERS[new Date(`${d.date}T00:00:00Z`).getUTCDay()] : [1, 8, 15, 22, 29].includes(day) ? String(day) : "";
            const strong = isToday || picked === i;
            return (
              <Text key={d.date} numberOfLines={1} style={[textStyle("caption2"), styles.label, { color: strong ? c.ink : c.ink3, fontFamily: isToday ? "Inter-Bold" : undefined }]}>
                {label}
              </Text>
            );
          })}
        </View>
      </View>

      <View style={[styles.divider, { backgroundColor: withAlpha(ink, 0.12) }]} />
      <View style={styles.stats}>
        {(
          [
            ["Came in", p.income, c.income],
            ["A usual day", overview.month.usualDay, overview.month.usualDay ? c.ink : c.ink3],
            ["Balance", balance, c.ink],
          ] as const
        ).map(([label, value, color], i) => (
          <View key={label} style={[styles.stat, i > 0 && { borderLeftWidth: 1, borderLeftColor: withAlpha(ink, 0.12), paddingLeft: 12 }, i < 2 && { paddingRight: 12 }]}>
            <Text variant="footnote" tone="ink2" numberOfLines={1}>
              {label}
            </Text>
            <Text style={[moneyText(17), { color, marginTop: 2 }]} numberOfLines={1} adjustsFontSizeToFit>
              {money(value)}
            </Text>
          </View>
        ))}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  header: { flexDirection: "row", alignItems: "center", gap: space.s },
  pills: { width: 160 },
  figureRow: { flexDirection: "row", alignItems: "center", gap: space.s, marginTop: space.m },
  eye: { width: 44, height: 44, borderRadius: 22, alignItems: "center", justifyContent: "center" },
  caption: { flexDirection: "row", alignItems: "center", gap: 4, marginTop: space.xs },
  chart: { marginTop: space.l },
  bars: { height: BARS_H, flexDirection: "row", alignItems: "flex-end", borderBottomWidth: 1 },
  slot: { flex: 1, alignItems: "center", justifyContent: "flex-end" },
  labels: { flexDirection: "row", marginTop: space.s },
  label: { flex: 1, textAlign: "center" },
  divider: { height: 1, marginTop: 16, marginBottom: 16 },
  stats: { flexDirection: "row" },
  stat: { flex: 1 },
});
