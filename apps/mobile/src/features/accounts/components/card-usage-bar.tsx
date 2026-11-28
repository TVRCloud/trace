import { cardUsage } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { rowColors, space } from "@trace/ui-tokens";
import { StyleSheet, View } from "react-native";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";

const LEVEL_COLOR = { low: rowColors.green, mid: rowColors.amber, high: rowColors.red } as const;

/** How much of a card's limit is used (old GlowBar): green under 30%, amber to 70%, red above. */
export function CardUsageBar({ balance, limit }: { balance: number; limit: number }) {
  const { c } = useTheme();
  const usage = cardUsage(balance, limit);
  const percent = Math.min(100, Math.round(usage.ratio * 100));
  const color = LEVEL_COLOR[usage.level];
  return (
    <View style={styles.wrap}>
      <View
        accessible
        accessibilityRole="progressbar"
        accessibilityLabel="Credit used"
        accessibilityValue={{ min: 0, max: 100, now: percent, text: `${percent}% of the limit used` }}
        style={[styles.track, { backgroundColor: c.card2 }]}
      >
        <View style={[styles.fill, { width: `${percent}%`, backgroundColor: color, shadowColor: color }]} />
      </View>
      <View style={styles.row}>
        <Text variant="footnote" tone="ink2">
          {formatMoney(usage.used, { whole: true })} of {formatMoney(limit, { whole: true })} used
        </Text>
        <Text variant="footnote" tone={usage.over ? "expense" : "ink2"}>
          {usage.over ? "Over the limit" : `${formatMoney(usage.available, { whole: true })} available`}
        </Text>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s },
  track: { height: 8, borderRadius: 4, overflow: "hidden" },
  fill: { height: "100%", borderRadius: 4, shadowOpacity: 0.6, shadowRadius: 6, elevation: 2 },
  row: { flexDirection: "row", justifyContent: "space-between", gap: space.s, flexWrap: "wrap" },
});
