import { useQuery } from "@tanstack/react-query";
import { netWorthOf } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { dayLabel } from "@trace/shared/transactions";
import { radii, rowColors, space } from "@trace/ui-tokens";
import { router } from "expo-router";
import { ChartPie, ChevronRight, HandCoins, LayoutGrid, NotebookPen, Target, Wallet } from "lucide-react-native";
import type { ReactNode } from "react";
import { Pressable, ScrollView, StyleSheet, View, useWindowDimensions } from "react-native";
import { AccountCard } from "@/components/brand/account-card";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { GroupedSection } from "@/components/ui/grouped-section";
import { InlineMessage } from "@/components/ui/inline-message";
import { LedgerRow } from "@/components/ui/ledger-row";
import { RowIcon } from "@/components/ui/row-icon";
import { SectionHeader } from "@/components/ui/section-header";
import { Skeleton, SkeletonRows } from "@/components/ui/skeleton";
import { Slab } from "@/components/ui/slab";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { useWindowClass } from "@/hooks/use-window-class";
import { accountsQuery } from "@/lib/accounts";
import { authClient } from "@/lib/auth-client";
import { categoriesQuery } from "@/lib/categories";
import { moneyText, textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { overviewQuery } from "../api/overview-api";
import { OverviewHero } from "./overview-hero";
import { SpendingCard } from "./spending-card";

/**
 * Overview (old Home, measured from the old app): the hero, payments to
 * review, Accounts, Your plan, Latest transactions and Spending, each section
 * under a SectionHeader. Two columns on wide windows.
 */
export function OverviewScreen({ banner }: { banner?: ReactNode }) {
  const { c } = useTheme();
  const { data } = authClient.useSession();
  const { windowClass } = useWindowClass();
  const { fontScale } = useWindowDimensions();
  const overview = useQuery(overviewQuery);
  const accounts = useQuery(accountsQuery);
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((x) => [x.id, x]));
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const accountNames = new Map(live.map((a) => [a.id, a.name]));
  const first = data?.user.name.split(" ")[0];
  const refresh = () => void Promise.all([overview.refetch(), accounts.refetch()]);

  let body: ReactNode;
  if (overview.isPending || accounts.isPending) {
    body = (
      <View style={styles.gap12}>
        <Skeleton height={340} radius={radii.xl} />
        <SkeletonRows count={3} />
      </View>
    );
  } else if (overview.isError || accounts.isError) {
    body = (
      <View style={styles.gap12}>
        <InlineMessage warn message="Your overview didn't load. Check your connection and try again." />
        <Button variant="secondary" label="Try again" onPress={refresh} />
      </View>
    );
  } else if (!live.length) {
    body = (
      <Slab tint={c.hero}>
        <EmptyState icon={Wallet} title="Start with an account" body="Add a bank account, cash or a card, then your first payments, and this fills in." action={<Button label="Add an account" onPress={() => router.navigate("/accounts")} />} />
      </Slab>
    );
  } else {
    const o = overview.data;
    const b = o.budgets;
    const budgetLine = !b.count ? "Set a monthly budget" : b.limit - b.spent >= 0 ? `${formatMoney(b.limit - b.spent, { whole: true })} left` : `${formatMoney(b.spent - b.limit, { whole: true })} over`;
    const left = (
      <View>
        <OverviewHero overview={o} balance={netWorthOf(accounts.data).total} />
        {o.reviewCount ? (
          <Pressable accessibilityRole="button" onPress={() => router.push("/review")} style={styles.top12}>
            <Slab tint={c.hero}>
              <View style={styles.row}>
                <View style={[styles.count, { backgroundColor: withAlpha(c.hero, 0.18) }]}>
                  <Text style={[moneyText(17), { color: c.link }]}>{o.reviewCount}</Text>
                </View>
                <View style={styles.flex}>
                  <Text style={[textStyle("subhead"), { color: c.ink }]}>{o.reviewCount === 1 ? "1 payment to review" : `${o.reviewCount} payments to review`}</Text>
                  <Text variant="footnote" tone="ink2">
                    Check what came in from your bank
                  </Text>
                </View>
                <ChevronRight size={24} color={c.ink3} />
              </View>
            </Slab>
          </Pressable>
        ) : null}
        <SectionHeader title="Accounts" action="See all" onAction={() => router.navigate("/accounts")} />
        <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.strip} style={styles.stripWrap}>
          {live.map((a) => (
            <Pressable key={a.id} accessibilityRole="button" onPress={() => router.navigate({ pathname: "/activity", params: { accountId: a.id } })} style={{ width: 188 }}>
              <AccountCard account={a} />
            </Pressable>
          ))}
        </ScrollView>
        <SectionHeader title="Your plan" />
        <View style={[styles.tiles, fontScale > 1.3 && styles.tilesSingle]}>
          <PlanTile icon={Target} color={rowColors.amber} title="Budgets" line={budgetLine} single={fontScale > 1.3} />
          <PlanTile icon={ChartPie} color={rowColors.teal} title="Goals" line="Coming soon" single={fontScale > 1.3} />
          <PlanTile icon={HandCoins} color={rowColors.purple} title="Lent and borrowed" line="Coming soon" single={fontScale > 1.3} />
          <PlanTile icon={LayoutGrid} color={rowColors.graphite} title="All of Plan" line="Budgets, goals and bills" single={fontScale > 1.3} />
        </View>
      </View>
    );
    const right = (
      <View>
        <SectionHeader title="Latest transactions" action="See all" onAction={() => router.navigate("/activity")} />
        {o.recent.length ? (
          <GroupedSection indent={72}>
            {o.recent.map((t) => {
              const cat = categories.get(t.categoryId ?? "");
              const from = accountNames.get(t.accountId) ?? "Account";
              return (
                <LedgerRow
                  key={t.id}
                  type={t.type}
                  amount={t.amount}
                  category={cat}
                  title={t.payee || (t.type === "transfer" ? "Transfer" : (cat?.name ?? "Other"))}
                  subtitle={t.type === "transfer" ? `${from} to ${accountNames.get(t.toAccountId ?? "") ?? "Account"}` : `${t.type === "expense" ? "Paid" : "Received"} · ${from} · ${dayLabel(t.localDate, o.today)}`}
                  onPress={() => router.push({ pathname: "/new-entry", params: { id: t.id } })}
                />
              );
            })}
          </GroupedSection>
        ) : (
          <GroupedSection>
            <EmptyState icon={NotebookPen} title="No transactions yet" body="Write one in with New entry. Bank messages this phone captures land here too." />
          </GroupedSection>
        )}
        <SectionHeader title="Spending" />
        <SpendingCard overview={o} categories={categories} />
      </View>
    );
    body =
      windowClass === "expanded" ? (
        <View style={styles.columns}>
          <View style={styles.flex}>{left}</View>
          <View style={styles.flex}>{right}</View>
        </View>
      ) : (
        <View>
          {left}
          {right}
        </View>
      );
  }

  return (
    <LargeTitleScreen title={first ? `Hi, ${first}` : "Hi there"} showProfile onRefresh={refresh} refreshing={overview.isRefetching}>
      {banner ? <View style={{ marginBottom: space.m }}>{banner}</View> : null}
      {body}
    </LargeTitleScreen>
  );
}

function PlanTile({ icon, color, title, line, single }: { icon: typeof Target; color: string; title: string; line: string; single: boolean }) {
  const { c } = useTheme();
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={`${title}, ${line}`} onPress={() => router.push("/plan")} style={single ? styles.tileSingle : styles.tile}>
      <Slab style={styles.tileFill}>
        <RowIcon icon={icon} color={color} />
        <Text style={[textStyle("subhead"), { color: c.ink, marginTop: space.m }]} numberOfLines={2}>
          {title}
        </Text>
        <Text variant="footnote" tone="ink2" numberOfLines={2} style={{ marginTop: 2 }}>
          {line}
        </Text>
      </Slab>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  flex: { flex: 1 },
  gap12: { gap: space.m },
  top12: { marginTop: space.m },
  row: { flexDirection: "row", alignItems: "center", gap: space.m },
  count: { minWidth: 44, height: 44, borderRadius: 22, alignItems: "center", justifyContent: "center", paddingHorizontal: space.s },
  columns: { flexDirection: "row", gap: space.l, alignItems: "flex-start" },
  stripWrap: { overflow: "visible", marginHorizontal: -space.gutter },
  strip: { gap: space.m, paddingHorizontal: space.gutter, paddingBottom: space.m },
  tiles: { flexDirection: "row", flexWrap: "wrap", gap: space.s },
  tilesSingle: { flexDirection: "column" },
  tile: { width: "48.5%", flexGrow: 1 },
  tileSingle: { width: "100%" },
  tileFill: { flex: 1 },
});
