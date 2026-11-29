import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { rowColors, space } from "@trace/ui-tokens";
import { MoreHorizontal } from "lucide-react-native";
import { StyleSheet, View } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { Slab } from "@/components/ui/slab";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { moneyText, textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";

/** Spending this month by category (old SpendingCard): tinted Slab, 32 figure, 10-tall bar, top 4 rows. */
export function SpendingCard({ overview, categories }: { overview: Overview; categories: Map<string, Category> }) {
  const { c } = useTheme();
  const total = overview.month.spent;
  const first = categories.get(overview.byCategory[0]?.categoryId ?? "");
  const top = overview.byCategory.slice(0, 4);
  const rest = overview.byCategory.slice(4).reduce((s, x) => s + x.spent, 0);
  const row = (key: string, token: React.ReactNode, label: string, spent: number) => (
    <View key={key} style={styles.row}>
      {token}
      <Text style={[textStyle("subhead"), { color: c.ink, flex: 1 }]} numberOfLines={1}>
        {label}
      </Text>
      <View style={styles.right}>
        <Text style={[moneyText(15, 600), { color: c.ink }]}>{formatMoney(spent, { whole: true })}</Text>
        <Text variant="footnote" tone="ink3">
          {Math.round((spent / total) * 100)}%
        </Text>
      </View>
    </View>
  );
  return (
    <Slab tint={first ? rowColors[first.color] : undefined}>
      <Text variant="bodySm" tone="ink2">
        Spent this month
      </Text>
      <Text style={[moneyText(32), { color: c.ink, marginTop: space.xs, lineHeight: 34 }]}>{formatMoney(total, { whole: true })}</Text>
      {total ? (
        <>
          <View style={styles.bar} importantForAccessibility="no-hide-descendants">
            {overview.byCategory.slice(0, 4).map((x) => (
              <View key={x.categoryId} style={{ flex: x.spent, height: 10, borderRadius: 5, backgroundColor: rowColors[categories.get(x.categoryId)?.color ?? "graphite"] }} />
            ))}
            {rest ? <View style={{ flex: rest, height: 10, borderRadius: 5, backgroundColor: withAlpha(c.ink3, 0.45) }} /> : null}
          </View>
          <View style={styles.rows}>
            {top.map((x) => row(x.categoryId, <CategoryToken category={categories.get(x.categoryId)} shape="tile" size={36} />, categories.get(x.categoryId)?.name ?? "Other", x.spent))}
            {rest
              ? row(
                  "rest",
                  <View style={[styles.restIcon, { backgroundColor: withAlpha(c.ink3, 0.16) }]}>
                    <MoreHorizontal size={18} color={c.ink2} />
                  </View>,
                  "Everything else",
                  rest,
                )
              : null}
          </View>
        </>
      ) : (
        <Text variant="bodySm" tone="ink2" style={{ marginTop: space.s }}>
          Nothing spent this month yet.
        </Text>
      )}
    </Slab>
  );
}

const styles = StyleSheet.create({
  bar: { flexDirection: "row", gap: 3, marginTop: space.m },
  rows: { marginTop: space.s },
  row: { flexDirection: "row", alignItems: "center", gap: space.m, paddingVertical: space.s },
  right: { alignItems: "flex-end", maxWidth: 150 },
  restIcon: { width: 36, height: 36, borderRadius: 18, alignItems: "center", justifyContent: "center" },
});
