import { useInfiniteQuery, useQuery } from "@tanstack/react-query";
import { addDays, localDate } from "@trace/shared/accounts";
import { startOfMonth, startOfWeek } from "@trace/shared/dates";
import { formatMoney } from "@trace/shared/money";
import { type TransactionType, dayLabel, groupByDay } from "@trace/shared/transactions";
import { router, useLocalSearchParams } from "expo-router";
import { CalendarDays, ChevronRight, CloudOff, MessageSquareText, NotebookPen, SearchX, Shapes, Smartphone, Wallet, X } from "lucide-react-native";
import { useEffect, useState } from "react";
import { ActivityIndicator, Pressable, StyleSheet, View } from "react-native";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { InlineMessage } from "@/components/ui/inline-message";
import { DayHeader } from "@/components/ui/day-header";
import { GroupedSection } from "@/components/ui/grouped-section";
import { LedgerRow } from "@/components/ui/ledger-row";
import { PillButton } from "@/components/ui/pill-button";
import { SearchField } from "@/components/ui/search-field";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { SkeletonRows } from "@/components/ui/skeleton";
import { Text } from "@/components/ui/text";
import { useSettings } from "@/hooks/use-settings";
import { useTheme } from "@/hooks/use-theme";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { reviewCountsQuery } from "@/lib/review-counts";
import { transactionsQuery } from "@/lib/transactions";
import { moneyText, textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { type Option, OptionSheet } from "./option-sheet";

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

  const reviews = useQuery(reviewCountsQuery).data;
  const toReview = reviews ? reviews.needsReview + reviews.couldntMatch : 0;

  return (
    <LargeTitleScreen
      title="Transactions"
      showProfile
      onRefresh={() => void list.refetch()}
      refreshing={list.isRefetching && !list.isFetchingNextPage}
      onNearEnd={() => list.hasNextPage && !list.isFetchingNextPage && void list.fetchNextPage()}
    >
      {toReview ? (
        <Pressable accessibilityRole="button" onPress={() => router.push("/review")} style={({ pressed }) => [styles.nudge, { backgroundColor: c.card, transform: [{ scale: pressed ? 0.98 : 1 }] }]}>
          <View style={[styles.badge, { backgroundColor: withAlpha(c.hero, 0.18) }]}>
            <Text style={[moneyText(15, 700), { color: c.link }]}>{toReview}</Text>
          </View>
          <View style={styles.flex}>
            <Text style={[textStyle("subhead"), { color: c.ink }]}>{toReview === 1 ? "1 payment to review" : `${toReview} payments to review`}</Text>
            <Text variant="footnote" tone="ink3">
              Check them before they count
            </Text>
          </View>
          <ChevronRight size={18} color={c.ink3} />
        </Pressable>
      ) : null}

      <View style={styles.searchRow}>
        <SearchField value={search} onChangeText={setSearch} placeholder="Search transactions" />
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={range ? "Change dates" : "Pick dates"}
          onPress={() => setSheet("range")}
          style={styles.dateTap}
        >
          <View style={[styles.dateDot, range ? { backgroundColor: withAlpha(c.hero, 0.18), borderColor: c.hero } : { backgroundColor: c.card2, borderColor: "transparent" }]}>
            <CalendarDays size={17} color={range ? c.link : c.ink2} />
          </View>
        </Pressable>
      </View>

      <SegmentedControl options={TYPES} value={type} onChange={setType} />

      <View style={styles.pills}>
        <PillButton icon={Wallet} label={accountId ? (accountMap.get(accountId)?.name ?? "Account") : "All accounts"} onPress={() => setSheet("account")} />
        <PillButton icon={Shapes} label={categoryId ? (categoryMap.get(categoryId)?.name ?? "Category") : "Category"} onPress={() => setSheet("category")} />
      </View>
      {range || categoryId ? (
        <View style={styles.chips}>
          {range ? <Chip label={RANGES.find((r) => r.value === range)?.label ?? ""} onRemove={() => setRange("")} /> : null}
          {categoryId ? <Chip label={categoryMap.get(categoryId)?.name ?? "Category"} onRemove={() => setCategoryId("")} /> : null}
        </View>
      ) : null}

      {list.isPending ? (
        <View style={styles.skeleton}>
          <View style={[styles.skeletonBar, { backgroundColor: c.card2 }]} />
          <SkeletonRows count={4} />
        </View>
      ) : list.isError ? (
        <EmptyState icon={CloudOff} title="Couldn't load" body="Your transactions didn't load. Check your connection." action={<Button variant="secondary" label="Try again" onPress={() => void list.refetch()} />} />
      ) : items.length === 0 ? (
        filtered ? (
          <EmptyState icon={SearchX} title="No matches" body="Nothing fits this search and these filters." action={<Button variant="secondary" label="Clear filters" onPress={clear} />} />
        ) : (
          <EmptyState
            icon={NotebookPen}
            title={EMPTY[type] ?? "No transactions yet"}
            body="Write one in with New entry. Bank messages this phone captures land here too."
            action={<Button label="New entry" onPress={() => router.push("/new-entry")} />}
          />
        )
      ) : (
        <>
          {groupByDay(items).map((day) => (
            <View key={day.date}>
              <DayHeader label={dayLabel(day.date, today)} trailing={day.net !== 0 ? `${day.net > 0 ? "+" : "−"}${formatMoney(Math.abs(day.net))}` : undefined} />
              <GroupedSection indent={72}>
                {day.items.map((t) => {
                  const cat = categoryMap.get(t.categoryId ?? "");
                  const from = accountMap.get(t.accountId)?.name ?? "Account";
                  return (
                    <LedgerRow
                      key={t.id}
                      type={t.type}
                      amount={t.amount}
                      category={cat}
                      title={t.payee || (t.type === "transfer" ? "Transfer" : (cat?.name ?? "Other"))}
                      subtitle={t.type === "transfer" ? `${from} to ${accountMap.get(t.toAccountId ?? "")?.name ?? "Account"}` : `${t.type === "expense" ? "Paid" : "Received"} · ${from}`}
                      channelIcon={t.source === "sms" ? MessageSquareText : t.source === "notification" ? Smartphone : undefined}
                      onPress={() => router.push({ pathname: "/new-entry", params: { id: t.id } })}
                    />
                  );
                })}
              </GroupedSection>
            </View>
          ))}
          <View style={styles.end}>
            {list.isFetchingNextPage ? (
              <ActivityIndicator color={c.ink2} />
            ) : list.isFetchNextPageError ? (
              <InlineMessage warn message="Couldn't load more transactions." />
            ) : list.hasNextPage ? (
              <Button variant="text" label="Show more" onPress={loadMore} />
            ) : items.length > 8 ? (
              <Text variant="footnote" tone="ink3">
                That's everything
              </Text>
            ) : null}
          </View>
        </>
      )}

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

function Chip({ label, onRemove }: { label: string; onRemove: () => void }) {
  const { c } = useTheme();
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={`Remove ${label}`} onPress={onRemove} style={[styles.chip, { borderColor: c.line2 }]}>
      <Text variant="caption" tone="ink">
        {label}
      </Text>
      <X size={14} color={c.ink2} />
    </Pressable>
  );
}

const styles = StyleSheet.create({
  flex: { flex: 1 },
  nudge: { flexDirection: "row", alignItems: "center", gap: 12, padding: 12, borderRadius: 26, marginBottom: 12 },
  badge: { minWidth: 36, height: 36, borderRadius: 18, paddingHorizontal: 8, alignItems: "center", justifyContent: "center" },
  searchRow: { flexDirection: "row", alignItems: "center", gap: 8, marginBottom: 12 },
  dateTap: { width: 44, height: 44, alignItems: "center", justifyContent: "center" },
  dateDot: { width: 36, height: 36, borderRadius: 18, borderWidth: 1.5, alignItems: "center", justifyContent: "center" },
  pills: { flexDirection: "row", flexWrap: "wrap", gap: 8, marginTop: 12 },
  chips: { flexDirection: "row", flexWrap: "wrap", gap: 8, marginTop: 8 },
  chip: { flexDirection: "row", alignItems: "center", gap: 6, minHeight: 32, paddingHorizontal: 12, borderRadius: 999, borderWidth: 1 },
  skeleton: { paddingTop: 24, gap: 12 },
  skeletonBar: { width: 90, height: 16, borderRadius: 6 },
  end: { alignItems: "center", paddingTop: 24, paddingBottom: 8 },
});
