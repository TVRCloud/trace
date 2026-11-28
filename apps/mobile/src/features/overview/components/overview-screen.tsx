import { useQuery } from "@tanstack/react-query";
import { type Account, accountOwes, accountSubtitle, netWorthOf } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { dayLabel } from "@trace/shared/transactions";
import { cardFaces, fixed, radii, rowColors, space } from "@trace/ui-tokens";
import { router } from "expo-router";
import { ChartPie, HandCoins, LayoutGrid, ListChecks, Target, Wallet } from "lucide-react-native";
import { Fragment, type ReactNode } from "react";
import { Pressable, ScrollView, StyleSheet, View } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { InlineMessage } from "@/components/ui/inline-message";
import { ListRow } from "@/components/ui/list-row";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { useWindowClass } from "@/hooks/use-window-class";
import { accountsQuery } from "@/lib/accounts";
import { authClient } from "@/lib/auth-client";
import { categoriesQuery } from "@/lib/categories";
import { moneyText } from "@/theme/typography";
import { overviewQuery } from "../api/overview-api";
import { OverviewHero } from "./overview-hero";
import { SpendingCard } from "./spending-card";

/**
 * Overview tab (old Home): "Hi, name", the spending hero, payments to review,
 * the accounts strip, Your plan, latest transactions and Spending. Two
 * columns on wide windows. `banner` is a slot the route fills ("Update available").
 */
export function OverviewScreen({ banner }: { banner?: ReactNode }) {
  const { c } = useTheme();
  const { data } = authClient.useSession();
  const { windowClass } = useWindowClass();
  const overview = useQuery(overviewQuery);
  const accounts = useQuery(accountsQuery);
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((x) => [x.id, x]));
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const first = data?.user.name.split(" ")[0];
  const refresh = () => void Promise.all([overview.refetch(), accounts.refetch()]);

  let body: ReactNode;
  if (overview.isPending || accounts.isPending) {
    body = <Squircle radius={radii.lg} fill={c.card} style={{ height: 340 }} />;
  } else if (overview.isError || accounts.isError) {
    body = (
      <View style={styles.stack}>
        <InlineMessage warn message="Your overview didn't load. Check your connection and try again." />
        <Button variant="secondary" label="Try again" onPress={refresh} />
      </View>
    );
  } else if (!live.length) {
    body = <EmptyState icon={Wallet} title="Start with an account" body="Add a bank account, cash or a card, then your first payments, and this fills in." action={<Button label="Add an account" onPress={() => router.navigate("/accounts")} />} />;
  } else {
    const o = overview.data;
    const left = (
      <View style={styles.stack}>
        <OverviewHero overview={o} balance={netWorthOf(accounts.data).total} />
        {o.reviewCount ? <ListRow icon={ListChecks} tint={rowColors.amber} title={`${o.reviewCount} payments to review`} detail="Check what came in from your bank" onPress={() => router.push("/review")} /> : null}
        <Section title="Accounts" action="See all" onAction={() => router.navigate("/accounts")}>
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.strip}>
            {live.map((a) => (
              <MiniCard key={a.id} account={a} />
            ))}
          </ScrollView>
        </Section>
        <Section title="Your plan">
          <View style={styles.tiles}>
            <PlanTile icon={Target} tint={rowColors.green} title="Budgets" detail={budgetDetail(o.budgets)} />
            <PlanTile icon={ChartPie} tint={rowColors.teal} title="Goals" detail="Coming soon" />
            <PlanTile icon={HandCoins} tint={rowColors.indigo} title="Lent and borrowed" detail="Coming soon" />
            <PlanTile icon={LayoutGrid} tint={rowColors.graphite} title="All of Plan" detail="Budgets, goals and bills" />
          </View>
        </Section>
      </View>
    );
    const right = (
      <View style={styles.stack}>
        <Section title="Latest transactions" action="See all" onAction={() => router.navigate("/activity")}>
          <Squircle radius={radii.lg} fill={c.card} style={styles.list}>
            {o.recent.length ? (
              o.recent.map((t, i) => {
                const cat = categories.get(t.categoryId ?? "");
                return (
                  <Fragment key={t.id}>
                    {i > 0 ? <View style={[styles.hairline, { backgroundColor: c.line2 }]} /> : null}
                    <Pressable accessibilityRole="button" onPress={() => router.push({ pathname: "/new-entry", params: { id: t.id } })} style={styles.row}>
                      <CategoryToken category={cat} transfer={t.type === "transfer"} size={40} />
                      <View style={styles.flex}>
                        <Text variant="body" numberOfLines={1}>
                          {t.payee || (t.type === "transfer" ? "Transfer" : (cat?.name ?? "Other"))}
                        </Text>
                        <Text variant="footnote" tone="ink2">
                          {dayLabel(t.localDate, o.today)}
                        </Text>
                      </View>
                      <Text style={[moneyText(16, 600), { color: t.type === "income" ? c.income : c.ink }]}>
                        {t.type === "expense" ? "−" : t.type === "income" ? "+" : ""}
                        {formatMoney(t.amount)}
                      </Text>
                    </Pressable>
                  </Fragment>
                );
              })
            ) : (
              <Text variant="bodySm" tone="ink2" style={styles.pad}>
                No transactions yet
              </Text>
            )}
          </Squircle>
        </Section>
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
        <View style={styles.stack}>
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

/** The Budgets tile's line (old Plan tile): "₹X left", "₹X over" or an invitation. */
function budgetDetail(b: { count: number; limit: number; spent: number }): string {
  if (!b.count) return "Set a monthly budget";
  const left = b.limit - b.spent;
  return left >= 0 ? `${formatMoney(left, { whole: true })} left` : `${formatMoney(-left, { whole: true })} over`;
}

function Section({ title, action, onAction, children }: { title: string; action?: string; onAction?: () => void; children: ReactNode }) {
  return (
    <View style={styles.section}>
      <View style={styles.sectionHead}>
        <Text variant="headline" accessibilityRole="header">
          {title}
        </Text>
        {action && onAction ? <Button variant="text" label={action} onPress={onAction} /> : null}
      </View>
      {children}
    </View>
  );
}

function MiniCard({ account: a }: { account: Account }) {
  const [from] = a.color ? [rowColors[a.color]] : cardFaces.type[a.type];
  const owes = accountOwes(a);
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={`${a.name}, ${formatMoney(a.balance)}`} onPress={() => router.navigate({ pathname: "/activity", params: { accountId: a.id } })}>
      <Squircle radius={radii.lg} fill={from} style={styles.mini}>
        <Text variant="caption" style={{ color: fixed.white, opacity: 0.8 }} numberOfLines={1}>
          {accountSubtitle(a)}
        </Text>
        <View>
          <Text variant="footnote" style={{ color: fixed.white, opacity: 0.85 }} numberOfLines={1}>
            {a.name}
          </Text>
          <Text style={[moneyText(20), { color: fixed.white }]} numberOfLines={1} adjustsFontSizeToFit>
            {owes ? "−" : ""}
            {formatMoney(Math.abs(a.balance), { whole: true })}
          </Text>
        </View>
      </Squircle>
    </Pressable>
  );
}

function PlanTile({ icon: Icon, tint, title, detail }: { icon: typeof Target; tint: string; title: string; detail: string }) {
  const { c } = useTheme();
  return (
    <Pressable accessibilityRole="button" onPress={() => router.push("/plan")} style={styles.tileWrap}>
      {({ pressed }) => (
        <Squircle radius={radii.lg} fill={pressed ? c.card2 : c.card} style={styles.tile}>
          <View style={[styles.tileIcon, { backgroundColor: tint }]}>
            <Icon size={18} color={fixed.white} />
          </View>
          <Text variant="headline" numberOfLines={1}>
            {title}
          </Text>
          <Text variant="footnote" tone="ink2" numberOfLines={2}>
            {detail}
          </Text>
        </Squircle>
      )}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  stack: { gap: space.l },
  columns: { flexDirection: "row", gap: space.l, alignItems: "flex-start" },
  flex: { flex: 1 },
  section: { gap: space.s },
  sectionHead: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingLeft: space.xs },
  strip: { gap: space.m, paddingRight: space.gutter },
  mini: { width: 188, height: 120, padding: space.gutter, justifyContent: "space-between" },
  tiles: { flexDirection: "row", flexWrap: "wrap", marginHorizontal: -space.xs },
  tileWrap: { width: "50%", padding: space.xs },
  tile: { padding: space.gutter, gap: space.xs, minHeight: 120 },
  tileIcon: { width: 32, height: 32, borderRadius: 16, alignItems: "center", justifyContent: "center", marginBottom: space.xs },
  list: { paddingVertical: space.xs },
  row: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 60, paddingHorizontal: space.gutter },
  hairline: { height: StyleSheet.hairlineWidth, marginLeft: space.gutter + 40 + space.m },
  pad: { padding: space.gutter },
});
