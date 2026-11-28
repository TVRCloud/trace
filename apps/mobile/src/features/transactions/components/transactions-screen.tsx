import { useInfiniteQuery, useQuery } from "@tanstack/react-query";
import { addDays, localDate } from "@trace/shared/accounts";
import { startOfMonth, startOfWeek } from "@trace/shared/dates";
import { formatMoney } from "@trace/shared/money";
import { type TransactionType, dayLabel, groupByDay } from "@trace/shared/transactions";
import { radii, space } from "@trace/ui-tokens";
import { router, useLocalSearchParams } from "expo-router";
import { ChevronDown, ReceiptText, Search, X } from "lucide-react-native";
import { Fragment, useEffect, useState } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { InlineMessage } from "@/components/ui/inline-message";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { TextField } from "@/components/ui/text-field";
import { useSettings } from "@/hooks/use-settings";
import { useTheme } from "@/hooks/use-theme";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { transactionsQuery } from "@/lib/transactions";
import { type Option, OptionSheet } from "./option-sheet";
import { TransactionRow } from "./transaction-row";

type Range = "" | "week" | "month" | "30d";
const TYPES = [
  { value: "", label: "All" },
  { value: "expense", label: "Spent" },
  { value: "income", label: "Income" },
  { value: "transfer", label: "Moved" },
] as const;
const RANGES: Option[] = [
  { value: "", label: "Any time" },
  { value: "week", label: "This week" },
  { value: "month", label: "This month" },
  { value: "30d", label: "Last 30 days" },
];
const EMPTY: Record<string, string> = { "": "No transactions yet", expense: "No spending yet", income: "No income yet", transfer: "No transfers yet" };

/**
 * Transactions tab (old Activity): search (waits 350 ms), Spent / Income /
 * Moved, account, category and date pills, rows by day with the day's net,
 * more as you scroll, "That's everything" at the end. Tap a row to edit it.
 */
export function TransactionsScreen() {
  const { c } = useTheme();
  const params = useLocalSearchParams<{ accountId?: string }>();
  const settings = useSettings();
  const accounts = useQuery(accountsQuery);
  const categories = useQuery(categoriesQuery);
  const [search, setSearch] = useState("");
  const [q, setQ] = useState("");
  const [type, setType] = useState<TransactionType | "">("");
  const [accountId, setAccountId] = useState(params.accountId ?? "");
  const [categoryId, setCategoryId] = useState("");
  const [range, setRange] = useState<Range>("");
  const [sheet, setSheet] = useState<"account" | "category" | "range" | null>(null);

  useEffect(() => {
    const timer = setTimeout(() => setQ(search.trim()), 350);
    return () => clearTimeout(timer);
  }, [search]);
  useEffect(() => {
    if (params.accountId) setAccountId(params.accountId);
  }, [params.accountId]);

  const today = localDate();
  const from = range === "week" ? startOfWeek(today, settings.weekStartsOn) : range === "month" ? startOfMonth(today) : range === "30d" ? addDays(today, -29) : undefined;
  const list = useInfiniteQuery(transactionsQuery({ q: q || undefined, type: type || undefined, accountId: accountId || undefined, categoryId: categoryId || undefined, from }));
  const items = list.data?.pages.flatMap((p) => p.items) ?? [];
  const accountMap = new Map((accounts.data ?? []).map((a) => [a.id, a]));
  const categoryMap = new Map((categories.data ?? []).map((x) => [x.id, x]));
  const filtered = !!(q || type || accountId || categoryId || range);
  const loadMore = () => void list.fetchNextPage();
  const clear = () => {
    setSearch("");
    setType("");
    setAccountId("");
    setCategoryId("");
    setRange("");
  };

  const pill = (label: string, active: boolean, onPress: () => void) => (
    <Pressable accessibilityRole="button" onPress={onPress} style={[styles.pill, { backgroundColor: active ? c.primary : c.card }]}>
      <Text variant="footnote" style={{ color: active ? c.onPrimary : c.ink, fontFamily: "Inter-SemiBold" }} numberOfLines={1}>
        {label}
      </Text>
      <ChevronDown size={14} color={active ? c.onPrimary : c.ink2} />
    </Pressable>
  );

  return (
    <LargeTitleScreen
      title="Transactions"
      showProfile
      onRefresh={() => void list.refetch()}
      refreshing={list.isRefetching && !list.isFetchingNextPage}
      onNearEnd={() => list.hasNextPage && !list.isFetchingNextPage && void list.fetchNextPage()}
    >
      <View style={styles.stack}>
        <TextField label="Search transactions" hideLabel icon={Search} placeholder="Search transactions" value={search} onChangeText={setSearch} autoCorrect={false} returnKeyType="search" />
        <SegmentedControl options={TYPES} value={type} onChange={setType} />
        <View style={styles.pills}>
          {pill(accountId ? (accountMap.get(accountId)?.name ?? "Account") : "All accounts", !!accountId, () => setSheet("account"))}
          {pill(categoryId ? (categoryMap.get(categoryId)?.name ?? "Category") : "Category", !!categoryId, () => setSheet("category"))}
          {pill(RANGES.find((r) => r.value === range)?.label ?? "Any time", !!range, () => setSheet("range"))}
          {filtered ? (
            <Pressable accessibilityRole="button" accessibilityLabel="Clear filters" onPress={clear} style={[styles.pill, { backgroundColor: c.card }]}>
              <X size={14} color={c.ink2} />
              <Text variant="footnote" tone="ink2">
                Clear
              </Text>
            </Pressable>
          ) : null}
        </View>

        {list.isPending ? (
          [0, 1, 2].map((i) => <Squircle key={i} radius={radii.lg} fill={c.card} style={{ height: 180 }} />)
        ) : list.isError ? (
          <>
            <InlineMessage warn message="Your transactions didn't load. Check your connection and try again." />
            <Button variant="secondary" label="Try again" onPress={() => void list.refetch()} />
          </>
        ) : items.length === 0 ? (
          filtered ? (
            <EmptyState icon={Search} title="No matches" body="Nothing fits this search and these filters." action={<Button variant="secondary" label="Clear filters" onPress={clear} />} />
          ) : (
            <EmptyState icon={ReceiptText} title={EMPTY[type] ?? "No transactions yet"} body="Add what you spend and receive, and it shows here by day." action={<Button label="New entry" onPress={() => router.push("/new-entry")} />} />
          )
        ) : (
          <>
            {groupByDay(items).map((day) => (
              <View key={day.date} style={styles.day}>
                <View style={styles.dayHeader}>
                  <Text variant="subhead" tone="ink2" accessibilityRole="header">
                    {dayLabel(day.date, today)}
                  </Text>
                  {day.net !== 0 ? (
                    <Text variant="footnote" tone={day.net > 0 ? "income" : "ink2"}>
                      {day.net > 0 ? "+" : "−"}
                      {formatMoney(Math.abs(day.net))}
                    </Text>
                  ) : null}
                </View>
                <Squircle radius={radii.lg} fill={c.card} style={styles.card}>
                  {day.items.map((t, i) => (
                    <Fragment key={t.id}>
                      {i > 0 ? <View style={[styles.hairline, { backgroundColor: c.line2 }]} /> : null}
                      <TransactionRow t={t} category={categoryMap.get(t.categoryId ?? "")} accounts={accountMap} onPress={() => router.push({ pathname: "/new-entry", params: { id: t.id } })} />
                    </Fragment>
                  ))}
                </Squircle>
              </View>
            ))}
            <View style={styles.end}>
              {list.isFetchingNextPage ? (
                <Text variant="footnote" tone="ink2">
                  Loading more…
                </Text>
              ) : list.isFetchNextPageError ? (
                <Button variant="text" label="Couldn't load more transactions. Try again" onPress={loadMore} />
              ) : list.hasNextPage ? (
                <Button variant="text" label="Show more" onPress={loadMore} />
              ) : (
                <Text variant="footnote" tone="ink3">
                  That's everything
                </Text>
              )}
            </View>
          </>
        )}
      </View>

      <OptionSheet
        open={sheet === "account"}
        title="Account"
        options={[{ value: "", label: "All accounts" }, ...(accounts.data ?? []).map((a) => ({ value: a.id, label: a.name, detail: a.archivedAt ? "Archived" : undefined }))]}
        value={accountId}
        onPick={setAccountId}
        onClose={() => setSheet(null)}
      />
      <OptionSheet
        open={sheet === "category"}
        title="Category"
        options={[{ value: "", label: "Any category" }, ...(categories.data ?? []).filter((x) => x.archivedAt === null).map((x) => ({ value: x.id, label: x.name, detail: x.kind === "income" ? "Income" : undefined }))]}
        value={categoryId}
        onPick={setCategoryId}
        onClose={() => setSheet(null)}
      />
      <OptionSheet open={sheet === "range"} title="Dates" options={RANGES} value={range} onPick={(v) => setRange(v as Range)} onClose={() => setSheet(null)} />
    </LargeTitleScreen>
  );
}

const styles = StyleSheet.create({
  stack: { gap: space.m },
  pills: { flexDirection: "row", flexWrap: "wrap", gap: space.s },
  pill: { flexDirection: "row", alignItems: "center", gap: space.xs, minHeight: 36, paddingHorizontal: space.m, borderRadius: radii.pill },
  day: { gap: space.xs },
  dayHeader: { flexDirection: "row", justifyContent: "space-between", alignItems: "baseline", paddingHorizontal: space.xs },
  card: { paddingVertical: space.xs },
  hairline: { height: StyleSheet.hairlineWidth, marginLeft: space.gutter + 44 + space.m },
  end: { alignItems: "center", paddingVertical: space.m },
});
