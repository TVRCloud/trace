import { useQuery } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import { type Budget, budgetLevel, dailyPace, monthTotals, sortBudgets } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { addMonths, daysBetween, daysInMonth } from "@trace/shared/dates";
import { formatMoney } from "@trace/shared/money";
import { monthName } from "@trace/shared/transactions";
import { radii } from "@trace/ui-tokens";
import { CalendarClock, ChevronLeft, ChevronRight, CircleAlert, CircleCheck, CirclePause, HandCoins, PiggyBank, Plus, Target, TriangleAlert } from "lucide-react-native";
import { useState } from "react";
import { Alert, Pressable, StyleSheet, View } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { RoundIconButton } from "@/components/navigation/bar-buttons";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { InlineMessage } from "@/components/ui/inline-message";
import { GlowBar } from "@/components/ui/glow-bar";
import { RowIcon } from "@/components/ui/row-icon";
import { Skeleton } from "@/components/ui/skeleton";
import { Slab } from "@/components/ui/slab";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { categoriesQuery } from "@/lib/categories";
import { Haptics } from "@/lib/haptics";
import { moneyText, textStyle } from "@/theme/typography";
import { budgetsQuery } from "../api/budgets-api";
import { BudgetSheet, type SheetState } from "./budget-sheet";
import { BudgetRing, levelColor } from "./budget-ring";

const soon = (what: string) => Alert.alert("Coming soon", `${what} arrives with a later update.`);

/**
 * Plan (pushed; old Plan → Budgets): the month bar, the ring hero with
 * what's left and a daily pace, a tile per budget (most used first), and the
 * plans still to come.
 */
export function PlanScreen() {
  const { c } = useTheme();
  const today = localDate();
  const [month, setMonth] = useState(today.slice(0, 7));
  const [sheet, setSheet] = useState<SheetState>(null);
  const query = useQuery(budgetsQuery(month));
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((x) => [x.id, x]));
  const list = sortBudgets(query.data?.budgets ?? []);
  const totals = monthTotals(list);
  const [y, m] = month.split("-").map(Number);
  const thisMonth = month === today.slice(0, 7);
  const daysLeft = thisMonth ? daysBetween(today, `${month}-${String(daysInMonth(`${month}-01`)).padStart(2, "0")}`) : 0;
  const pace = thisMonth ? dailyPace(totals.left, daysLeft) : null;
  const add = () => setSheet({ mode: "create", month, taken: list.map((b) => b.categoryId) });
  const go = (by: number) => {
    Haptics.select();
    setMonth(addMonths(month, by));
  };

  const ring = (
    <Slab radius={radii.xl} padding={0} style={styles.heroSlab}>
      <BudgetRing share={totals.limit ? totals.spent / totals.limit : 0} level={totals.level}>
        <Text style={[moneyText(34), { color: totals.left < 0 ? c.expense : c.ink }]} numberOfLines={1} adjustsFontSizeToFit>
          {formatMoney(Math.abs(totals.left), { whole: true })}
        </Text>
        <Text variant="bodySm" tone="ink2" style={{ marginTop: 2 }}>
          {totals.left < 0 ? "Over this month" : "Left this month"}
        </Text>
      </BudgetRing>
      <Text variant="bodySm" style={[styles.center, { color: c.ink, marginTop: 24 }]}>
        {formatMoney(totals.spent, { whole: true })} spent of {formatMoney(totals.limit, { whole: true })}
      </Text>
      {pace ? (
        <Text variant="footnote" tone="ink3" style={[styles.center, { marginTop: 4 }]}>
          About {formatMoney(pace, { whole: true })} a day for {daysLeft} more {daysLeft === 1 ? "day" : "days"}
        </Text>
      ) : null}
    </Slab>
  );

  return (
    <LargeTitleScreen title="Plan" back actions={<RoundIconButton icon={Plus} label="Add budget" onPress={add} />} onRefresh={() => void query.refetch()} refreshing={query.isRefetching}>
      <Text variant="headline" tone="ink2" accessibilityRole="header" style={styles.group}>
        Budgets
      </Text>
      <View style={styles.monthBar}>
        <RoundIconButton icon={ChevronLeft} label="Previous month" onPress={() => go(-1)} />
        <Text variant="headline" style={styles.monthTitle}>
          {monthName(m ?? 1)} {y}
        </Text>
        <RoundIconButton icon={ChevronRight} label="Next month" onPress={() => go(1)} />
      </View>

      {query.isPending ? (
        <View style={styles.gap12}>
          <Skeleton height={300} radius={radii.xl} />
          <Skeleton height={120} radius={radii.lg} />
        </View>
      ) : query.isError ? (
        <View style={styles.gap12}>
          <InlineMessage warn message="Your budgets didn't load. Check your connection and try again." />
          <Button variant="secondary" label="Try again" onPress={() => void query.refetch()} />
        </View>
      ) : list.length === 0 ? (
        <Slab tint={c.primary} padding={0} style={styles.empty}>
          <EmptyState icon={Target} title={`No budgets for ${monthName(m ?? 1)}`} body="Set a limit for a category and see how much is left as you spend." action={<Button label="Add a budget" onPress={add} />} />
        </Slab>
      ) : (
        <View style={styles.gap12}>
          {ring}
          {list.map((b) => (
            <BudgetTile key={b.id} budget={b} category={categories.get(b.categoryId)} onPress={() => setSheet({ mode: "edit", budget: b })} />
          ))}
        </View>
      )}

      <Text variant="headline" tone="ink2" accessibilityRole="header" style={styles.group}>
        Coming soon
      </Text>
      <Slab padding={0} style={styles.soon}>
        {(
          [
            [CalendarClock, "Bills and recurring", "Repeating payments and reminders"],
            [PiggyBank, "Goals", "Save towards something"],
            [HandCoins, "Lent and borrowed", "Money between you and others"],
          ] as const
        ).map(([Icon, title, line], i) => (
          <Pressable key={title} accessibilityRole="button" onPress={() => soon(title)}>
            {i > 0 ? <View style={[styles.soonDivider, { backgroundColor: c.line2 }]} /> : null}
            <View style={styles.soonRow}>
              <RowIcon icon={Icon} color={c.ink3} />
              <View style={styles.flex}>
                <Text style={[textStyle("subhead"), { color: c.ink2 }]}>{title}</Text>
                <Text variant="footnote" tone="ink3">
                  {line}
                </Text>
              </View>
              <View style={[styles.pill, { backgroundColor: c.card2 }]}>
                <Text style={[textStyle("caption"), { color: c.ink2, fontFamily: "Inter-Bold" }]}>Soon</Text>
              </View>
            </View>
          </Pressable>
        ))}
      </Slab>
      <BudgetSheet state={sheet} onClose={() => setSheet(null)} />
    </LargeTitleScreen>
  );
}

function BudgetTile({ budget: b, category, onPress }: { budget: Budget; category?: Category; onPress: () => void }) {
  const { c } = useTheme();
  const level = budgetLevel(b);
  const color = levelColor(level, c);
  const used = b.limit ? Math.round((b.spent / b.limit) * 100) : 0;
  const StatusIcon = level === "ok" ? CircleCheck : level === "near" ? TriangleAlert : level === "over" ? CircleAlert : CirclePause;
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={`${category?.name ?? "Budget"}, ${used}% used`} onPress={onPress} style={{ opacity: level === "paused" ? 0.7 : 1 }}>
      <Slab tint={level === "near" || level === "over" ? color : undefined}>
        <View style={styles.row}>
          <CategoryToken category={category} shape="tile" size={40} />
          <View style={styles.flex}>
            <Text style={[textStyle("subhead"), { color: c.ink }]} numberOfLines={2}>
              {category?.name ?? "Category"}
            </Text>
            <Text variant="footnote" tone="ink3">
              {formatMoney(b.spent, { whole: true })} of {formatMoney(b.limit, { whole: true })}
            </Text>
          </View>
        </View>
        <View style={{ marginTop: 12 }}>
          <GlowBar value={b.limit ? b.spent / b.limit : 0} color={color} ticks={b.alertPercent < 100 ? [b.alertPercent / 100] : []} />
        </View>
        <View style={styles.statusRow}>
          <View style={styles.status}>
            <StatusIcon size={14} color={color} />
            <Text variant="footnote" tone="ink3">
              {level === "paused" ? "Paused" : `${used}% used`}
            </Text>
          </View>
          <Text style={[textStyle("bodySm"), { color: b.spent > b.limit ? c.expense : c.ink, fontFamily: "Inter-Bold", fontVariant: ["tabular-nums"] }]}>
            {b.spent > b.limit ? `Over by ${formatMoney(b.spent - b.limit, { whole: true })}` : `${formatMoney(b.limit - b.spent, { whole: true })} left`}
          </Text>
        </View>
      </Slab>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  flex: { flex: 1 },
  center: { textAlign: "center" },
  group: { paddingHorizontal: 4, paddingTop: 24, paddingBottom: 8 },
  monthBar: { flexDirection: "row", alignItems: "center", marginBottom: 12 },
  monthTitle: { flex: 1, textAlign: "center" },
  gap12: { gap: 12 },
  heroSlab: { paddingHorizontal: 16, paddingVertical: 24 },
  empty: { paddingVertical: 8 },
  row: { flexDirection: "row", alignItems: "center", gap: 12 },
  statusRow: { flexDirection: "row", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 12, marginTop: 10 },
  status: { flexDirection: "row", alignItems: "center", gap: 5 },
  soon: { paddingVertical: 4, paddingHorizontal: 14 },
  soonRow: { flexDirection: "row", alignItems: "center", gap: 12, paddingVertical: 12 },
  soonDivider: { height: 1, marginLeft: 44 },
  pill: { paddingHorizontal: 8, paddingVertical: 4, borderRadius: 99 },
});
