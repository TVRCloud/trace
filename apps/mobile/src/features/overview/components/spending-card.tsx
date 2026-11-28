import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { radii, rowColors, space } from "@trace/ui-tokens";
import { StyleSheet, View } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { moneyText } from "@/theme/typography";

/** This month by category (old SpendingCard): 32 figure, a 10-tall stacked bar, the top 4 with share, then everything else. */
export function SpendingCard({ overview, categories }: { overview: Overview; categories: Map<string, Category> }) {
  const { c } = useTheme();
  const total = overview.month.spent;
  const rest = overview.byCategory.slice(4).reduce((s, x) => s + x.spent, 0);
  return (
    <Squircle radius={radii.lg} fill={c.card} style={styles.card}>
      <Text variant="headline">Spending</Text>
      <Text variant="caption" tone="ink2">
        Spent this month
      </Text>
      <Text style={[moneyText(32), { color: c.ink }]}>{formatMoney(total, { whole: true })}</Text>
      {total ? (
        <>
          <View style={styles.bar} importantForAccessibility="no-hide-descendants">
            {overview.byCategory.map((x) => (
              <View key={x.categoryId} style={{ flex: x.spent, backgroundColor: rowColors[categories.get(x.categoryId)?.color ?? "graphite"] }} />
            ))}
          </View>
          {overview.byCategory.slice(0, 4).map((x) => {
            const cat = categories.get(x.categoryId);
            return (
              <View key={x.categoryId} style={styles.row}>
                <CategoryToken category={cat} size={32} />
                <Text variant="bodySm" style={styles.flex} numberOfLines={1}>
                  {cat?.name ?? "Other"}
                </Text>
                <Text variant="bodySm">{formatMoney(x.spent, { whole: true })}</Text>
                <Text variant="caption" tone="ink2" style={styles.share}>
                  {Math.round((x.spent / total) * 100)}%
                </Text>
              </View>
            );
          })}
          {rest ? (
            <View style={styles.row}>
              <View style={{ width: 32 }} />
              <Text variant="bodySm" tone="ink2" style={styles.flex}>
                Everything else
              </Text>
              <Text variant="bodySm" tone="ink2">
                {formatMoney(rest, { whole: true })}
              </Text>
              <Text variant="caption" tone="ink2" style={styles.share}>
                {Math.round((rest / total) * 100)}%
              </Text>
            </View>
          ) : null}
        </>
      ) : (
        <Text variant="bodySm" tone="ink2">
          Nothing spent this month yet.
        </Text>
      )}
    </Squircle>
  );
}

const styles = StyleSheet.create({
  card: { padding: space.gutter, gap: space.s },
  bar: { flexDirection: "row", height: 10, gap: 2, borderRadius: 5, overflow: "hidden", marginVertical: space.s },
  row: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 44 },
  flex: { flex: 1 },
  share: { width: 40, textAlign: "right" },
});
