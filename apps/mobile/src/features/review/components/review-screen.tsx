import { useQuery } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import { type Capture, REASON_TEXT, type ReviewItem } from "@trace/shared/captures";
import { type Category, pickable } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { formatMoney } from "@trace/shared/money";
import { dayLabel, groupByDay } from "@trace/shared/transactions";
import { Check, ListChecks, MessageSquareText, Smartphone } from "lucide-react-native";
import { useState } from "react";
import { Pressable, ScrollView, StyleSheet, Switch, View } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { InlineMessage } from "@/components/ui/inline-message";
import { DayHeader } from "@/components/ui/day-header";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { SkeletonRows } from "@/components/ui/skeleton";
import { Text } from "@/components/ui/text";
import { useTransactionActions } from "@/hooks/use-transaction-actions";
import { useTheme } from "@/hooks/use-theme";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { moneyText, textStyle } from "@/theme/typography";
import { reviewQuery } from "../api/review-api";
import { useReviewActions } from "../hooks/use-review-actions";

/**
 * Review (pushed; old review screen): "Needs review" payments read from bank
 * messages to confirm, re-file or remove; "Couldn't match" messages to turn
 * into a payment or discard. Confirm all at the top.
 */
export function ReviewScreen() {
  const query = useQuery(reviewQuery);
  const categories = useQuery(categoriesQuery).data ?? [];
  const actions = useReviewActions();
  const [tab, setTab] = useState<"needs" | "match">("needs");
  const needs = query.data?.needsReview ?? [];
  const match = query.data?.couldntMatch ?? [];
  const today = localDate();
  const needDays = groupByDay(needs);

  return (
    <LargeTitleScreen title="Review" back onRefresh={() => void query.refetch()} refreshing={query.isRefetching}>
      <SegmentedControl
        options={[
          { value: "needs", label: needs.length ? `Needs review ${needs.length}` : "Needs review" },
          { value: "match", label: match.length ? `Couldn't match ${match.length}` : "Couldn't match" },
        ]}
        value={tab}
        onChange={setTab}
      />
      {query.isPending ? (
        <View style={styles.top24}>
          <SkeletonRows count={3} />
        </View>
      ) : query.isError ? (
        <View style={[styles.stack, styles.top24]}>
          <InlineMessage warn message="Review didn't load. Check your connection and try again." />
          <Button variant="secondary" label="Try again" onPress={() => void query.refetch()} />
        </View>
      ) : tab === "needs" ? (
        needs.length ? (
          needDays.map((day, d) => (
            <View key={day.date}>
              <DayHeader
                label={dayLabel(day.date, today)}
                action={d === 0 && needs.length > 1 ? <Button variant="text" label="Confirm all" onPress={() => actions.confirmAll.mutate()} /> : undefined}
              />
              <View style={styles.stack8}>
                {day.items.map((t) => (
                  <NeedsReviewCard key={t.id} item={t} categories={categories} />
                ))}
              </View>
            </View>
          ))
        ) : (
          <EmptyState icon={ListChecks} title="All caught up" body="Payments read from your bank messages show here until you confirm them." />
        )
      ) : match.length ? (
        <View style={[styles.stack8, styles.top24]}>
          {match.map((x) => (
            <CaptureCard key={x.id} capture={x} categories={categories} />
          ))}
        </View>
      ) : (
        <EmptyState icon={MessageSquareText} title="Nothing waiting" body="Messages we couldn't match to an account or read for sure wait here for you." />
      )}
      <Text variant="footnote" tone="ink3" style={styles.hint}>
        Confirm what's right; change the category, or remove what isn't yours.
      </Text>
    </LargeTitleScreen>
  );
}

function Source({ capture }: { capture: Capture | null }) {
  const { c } = useTheme();
  if (!capture) return null;
  const Icon = capture.channel === "sms" ? MessageSquareText : Smartphone;
  return (
    <View style={[styles.source, { backgroundColor: c.card2 }]}>
      <Icon size={14} color={c.ink2} />
      <Text style={[textStyle("caption"), { color: c.ink2, fontFamily: "Inter-Bold" }]} numberOfLines={1}>
        {capture.channel === "sms" ? "SMS" : "Notification"}
        {capture.bankName ? ` · ${capture.bankName}` : ""}
        {capture.last4 ? ` ••${capture.last4}` : ""}
      </Text>
    </View>
  );
}

function Chips({ categories, value, onChange }: { categories: Category[]; value: string; onChange: (id: string) => void }) {
  const { c } = useTheme();
  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.chips}>
      {categories.map((x) => (
        <Pressable key={x.id} accessibilityRole="radio" accessibilityState={{ checked: x.id === value }} onPress={() => onChange(x.id)} style={[styles.chip, { backgroundColor: x.id === value ? c.primary : c.card2 }]}>
          <Text variant="footnote" style={{ color: x.id === value ? c.onPrimary : c.ink }}>
            {x.name}
          </Text>
        </Pressable>
      ))}
    </ScrollView>
  );
}

function NeedsReviewCard({ item: t, categories }: { item: ReviewItem; categories: Category[] }) {
  const { c, dark } = useTheme();
  const accounts = new Map((useQuery(accountsQuery).data ?? []).map((a) => [a.id, a]));
  const [categoryId, setCategoryId] = useState(t.categoryId ?? "");
  const [remember, setRemember] = useState(false);
  const { confirm } = useReviewActions();
  const { update, remove } = useTransactionActions();
  const category = categories.find((x) => x.id === categoryId);

  const save = async () => {
    if (t.type !== "transfer" && categoryId && categoryId !== t.categoryId) await update.mutateAsync({ id: t.id, input: { categoryId } });
    confirm.mutate({ id: t.id, remember });
  };

  return (
    <View style={[styles.card, { backgroundColor: c.card }, !dark && styles.shadow]}>
      <View style={styles.row}>
        <CategoryToken category={category} transfer={t.type === "transfer"} size={40} />
        <View style={styles.flex}>
          <Text style={[textStyle("subhead"), { color: c.ink }]} numberOfLines={1}>
            {t.payee || category?.name || "Payment"}
          </Text>
          <Text variant="footnote" tone="ink2" numberOfLines={1}>
            {t.type === "income" ? "Received" : "Paid"} · {accounts.get(t.accountId)?.name ?? "Account"} · {dayLabel(t.localDate, localDate())}
          </Text>
          <Source capture={t.capture} />
        </View>
        <Text style={[moneyText(15, 700), { color: t.type === "income" ? c.income : c.expense }]}>
          {t.type === "income" ? "+" : "−"}
          {formatMoney(t.amount)}
        </Text>
      </View>
      {t.type !== "transfer" ? <Chips categories={pickable(categories, t.type === "income" ? "income" : "expense")} value={categoryId} onChange={setCategoryId} /> : null}
      {t.payee ? (
        <View style={styles.row}>
          <Text variant="footnote" tone="ink2" style={styles.flex}>
            Always do this for {t.payee}
          </Text>
          <Switch value={remember} onValueChange={setRemember} trackColor={{ true: c.hero }} />
        </View>
      ) : null}
      <View style={styles.actions}>
        <Button label="Confirm" icon={<Check size={18} color={c.onPrimary} />} loading={confirm.isPending || update.isPending} onPress={() => void save()} style={styles.flex} />
        <Button variant="secondary" label="Not mine" onPress={() => remove.mutate(t)} style={styles.flex} />
      </View>
      <Button variant="text" label="Mark duplicate" onPress={() => remove.mutate(t)} />
    </View>
  );
}

function CaptureCard({ capture: x, categories }: { capture: Capture; categories: Category[] }) {
  const { c, dark } = useTheme();
  const live = (useQuery(accountsQuery).data ?? []).filter((a) => a.archivedAt === null);
  const kind = x.type ?? "expense";
  const [accountId, setAccountId] = useState(x.accountId ?? live[0]?.id ?? "");
  const [categoryId, setCategoryId] = useState(pickable(categories, kind)[0]?.id ?? "");
  const [error, setError] = useState<string>();
  const { resolve, discard } = useReviewActions();
  const create = () => {
    if (!x.amount || !x.type) return setError("This message has no amount to add. Discard it, or add the payment by hand.");
    resolve.mutate(
      { id: x.id, input: { transactionId: newId(), accountId, categoryId, type: x.type, amount: x.amount, payee: x.merchant, rememberDigits: true } },
      { onError: (e) => setError(e.message) },
    );
  };
  return (
    <View style={[styles.card, { backgroundColor: c.card }, !dark && styles.shadow]}>
      <View style={styles.row}>
        <View style={styles.flex}>
          <Text style={[textStyle("subhead"), { color: c.ink }]} numberOfLines={1}>
            {x.merchant || x.bankName || x.sender || "Bank message"}
          </Text>
          <Text variant="footnote" tone="ink2">
            {x.reason ? REASON_TEXT[x.reason] : "Waiting"}
          </Text>
          <Source capture={x} />
        </View>
        <Text style={[moneyText(15, 700), { color: x.type === "income" ? c.income : c.expense }]}>{x.amount ? formatMoney(x.amount, { currency: x.currency ?? undefined }) : "—"}</Text>
      </View>
      <Text variant="caption" tone="ink2">
        Account
      </Text>
      <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.chips}>
        {live.map((a) => (
          <Pressable key={a.id} accessibilityRole="radio" accessibilityState={{ checked: a.id === accountId }} onPress={() => setAccountId(a.id)} style={[styles.chip, { backgroundColor: a.id === accountId ? c.primary : c.card2 }]}>
            <Text variant="footnote" style={{ color: a.id === accountId ? c.onPrimary : c.ink }}>
              {a.name}
            </Text>
          </Pressable>
        ))}
      </ScrollView>
      <Text variant="caption" tone="ink2">
        Category
      </Text>
      <Chips categories={pickable(categories, kind)} value={categoryId} onChange={setCategoryId} />
      <InlineMessage warn message={error} />
      <View style={styles.actions}>
        <Button label="Add payment" loading={resolve.isPending} onPress={create} style={styles.flex} />
        <Button variant="secondary" label="Discard" onPress={() => discard.mutate(x.id)} style={styles.flex} />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  stack: { gap: 12 },
  stack8: { gap: 8 },
  top24: { marginTop: 24 },
  hint: { paddingHorizontal: 16, paddingTop: 16 },
  card: { borderRadius: 22, padding: 14, gap: 10 },
  shadow: { shadowColor: "#000000", shadowOpacity: 0.06, shadowRadius: 12, shadowOffset: { width: 0, height: 2 }, elevation: 1 },
  row: { flexDirection: "row", alignItems: "center", gap: 12 },
  flex: { flex: 1 },
  source: { flexDirection: "row", alignItems: "center", gap: 5, alignSelf: "flex-start", paddingHorizontal: 8, paddingVertical: 4, borderRadius: 99, marginTop: 6 },
  chips: { gap: 8, paddingRight: 16 },
  chip: { minHeight: 36, paddingHorizontal: 12, borderRadius: 999, justifyContent: "center" },
  actions: { flexDirection: "row", gap: 8 },
});
