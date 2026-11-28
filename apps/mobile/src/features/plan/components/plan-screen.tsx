import { useQuery } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import { type Budget, budgetLevel, dailyPace, monthTotals, sortBudgets } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { addMonths, daysBetween, daysInMonth } from "@trace/shared/dates";
import { formatMoney } from "@trace/shared/money";
import { monthName } from "@trace/shared/transactions";
import { hero, radii, rowColors, space } from "@trace/ui-tokens";
import { CalendarClock, ChevronLeft, ChevronRight, HandCoins, PiggyBank, Plus, Target } from "lucide-react-native";
import { useState } from "react";
import { Alert, Pressable, StyleSheet, View } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { HeroCard } from "@/components/brand/hero-card";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { RoundIconButton } from "@/components/navigation/bar-buttons";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { InlineMessage } from "@/components/ui/inline-message";
import { ListRow } from "@/components/ui/list-row";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { categoriesQuery } from "@/lib/categories";
import { Haptics } from "@/lib/haptics";
import { moneyText } from "@/theme/typography";
import { budgetsQuery } from "../api/budgets-api";
import { BudgetSheet, type SheetState } from "./budget-sheet";
import { BudgetRing, LEVEL_COLOR } from "./budget-ring";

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

  return (
    <LargeTitleScreen title="Plan" back actions={<RoundIconButton icon={Plus} label="Add budget" onPress={add} />} onRefresh={() => void query.refetch()} refreshing={query.isRefetching}>
      <View style={styles.stack}>
        <Squircle radius={radii.pill} fill={c.card} style={styles.monthBar}>
          <Pressable accessibilityRole="button" accessibilityLabel="Previous month" onPress={() => go(-1)} style={styles.nav}>
            <ChevronLeft size={22} color={c.ink} />
          </Pressable>
          <Text variant="headline">
            {monthName(m ?? 1)} {y}
          </Text>
          <Pressable accessibilityRole="button" accessibilityLabel="Next month" onPress={() => go(1)} style={styles.nav}>
            <ChevronRight size={22} color={c.ink} />
          </Pressable>
        </Squircle>

        <HeroCard padding={space.l}>
          <BudgetRing share={totals.limit ? totals.spent / totals.limit : 0} level={totals.level}>
            <Text style={[moneyText(28), { color: hero.ink }]}>{formatMoney(Math.abs(totals.left), { whole: true })}</Text>
            <Text variant="caption" style={{ color: hero.ink2 }}>
              {totals.left < 0 ? "Over this month" : "Left this month"}
            </Text>
          </BudgetRing>
          <Text variant="footnote" style={[styles.center, { color: hero.ink2, marginTop: space.m }]}>
            {formatMoney(totals.spent, { whole: true })} spent of {formatMoney(totals.limit, { whole: true })}
          </Text>
          {pace ? (
            <Text variant="footnote" style={[styles.center, { color: hero.ink }]}>
              About {formatMoney(pace, { whole: true })} a day for {daysLeft} more {daysLeft === 1 ? "day" : "days"}
            </Text>
          ) : null}
        </HeroCard>

        {query.isPending ? (
          <Squircle radius={radii.lg} fill={c.card} style={{ height: 200 }} />
        ) : query.isError ? (
          <>
            <InlineMessage warn message="Your budgets didn't load. Check your connection and try again." />
            <Button variant="secondary" label="Try again" onPress={() => void query.refetch()} />
          </>
        ) : list.length === 0 ? (
          <EmptyState icon={Target} title={`No budgets for ${monthName(m ?? 1)}`} body="Set a limit for a category and see how much is left as you spend." action={<Button label="Add a budget" onPress={add} />} />
        ) : (
          list.map((b) => <BudgetTile key={b.id} budget={b} category={categories.get(b.categoryId)} onPress={() => setSheet({ mode: "edit", budget: b })} />)
        )}

        <View style={styles.more}>
          <ListRow icon={CalendarClock} tint={rowColors.blue} title="Bills and recurring" detail="Coming soon" onPress={() => soon("Bills")} />
          <ListRow icon={PiggyBank} tint={rowColors.teal} title="Goals" detail="Coming soon" onPress={() => soon("Goals")} />
          <ListRow icon={HandCoins} tint={rowColors.indigo} title="Lent and borrowed" detail="Coming soon" onPress={() => soon("Lent and borrowed")} />
        </View>
      </View>
      <BudgetSheet state={sheet} onClose={() => setSheet(null)} />
    </LargeTitleScreen>
  );
}

function BudgetTile({ budget: b, category, onPress }: { budget: Budget; category?: Category; onPress: () => void }) {
  const { c } = useTheme();
  const level = budgetLevel(b);
  const used = b.limit ? Math.round((b.spent / b.limit) * 100) : 0;
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={`${category?.name ?? "Budget"}, ${used}% used`} onPress={onPress}>
      {({ pressed }) => (
        <Squircle radius={radii.lg} fill={pressed ? c.card2 : c.card} stroke={level === "over" ? c.expense : undefined} strokeWidth={1.5} style={styles.tile}>
          <View style={styles.row}>
            <CategoryToken category={category} size={40} />
            <View style={styles.flex}>
              <Text variant="headline" numberOfLines={1}>
                {category?.name ?? "Category"}
              </Text>
              <Text variant="footnote" tone="ink2">
                {formatMoney(b.spent, { whole: true })} of {formatMoney(b.limit, { whole: true })}
              </Text>
            </View>
          </View>
          <View style={[styles.track, { backgroundColor: c.card2 }]}>
            <View style={{ width: `${Math.min(100, used)}%`, height: "100%", borderRadius: 4, backgroundColor: LEVEL_COLOR[level] }} />
            <View style={[styles.tick, { left: `${b.alertPercent}%`, backgroundColor: c.ink3 }]} />
          </View>
          <View style={styles.row}>
            <Text variant="footnote" tone={level === "over" ? "expense" : "ink2"} style={styles.flex}>
              {level === "paused" ? "Paused" : `${used}% used`}
            </Text>
            <Text variant="footnote">{b.spent > b.limit ? `Over by ${formatMoney(b.spent - b.limit, { whole: true })}` : `${formatMoney(b.limit - b.spent, { whole: true })} left`}</Text>
          </View>
        </Squircle>
      )}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  stack: { gap: space.m },
  monthBar: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", padding: space.xs },
  nav: { width: 44, height: 44, alignItems: "center", justifyContent: "center" },
  center: { textAlign: "center" },
  tile: { padding: space.gutter, gap: space.m },
  row: { flexDirection: "row", alignItems: "center", gap: space.m },
  flex: { flex: 1 },
  track: { height: 8, borderRadius: 4 },
  tick: { position: "absolute", top: -3, width: 2, height: 14, borderRadius: 1 },
  more: { gap: space.s, marginTop: space.m },
});
