import { useQuery } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import { pickable } from "@trace/shared/categories";
import { formatMoney, parseAmount } from "@trace/shared/money";
import { shortDate } from "@trace/shared/transactions";
import { layout, radii, space } from "@trace/ui-tokens";
import { router, useLocalSearchParams } from "expo-router";
import { CalendarDays, Check, Wallet } from "lucide-react-native";
import { useState } from "react";
import { Pressable, ScrollView, StyleSheet, TextInput, View } from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { AmountKeypad } from "@/components/ui/amount-keypad";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { InlineMessage } from "@/components/ui/inline-message";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { Shake } from "@/components/ui/shake";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useSettings } from "@/hooks/use-settings";
import { useTheme } from "@/hooks/use-theme";
import { categoriesQuery } from "@/lib/categories";
import { moneyText, textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { useEntryForm } from "../hooks/use-entry-form";
import { AccountPicker } from "./account-picker";
import { CategoryPickerGrid } from "./category-picker-grid";
import { DatePicker } from "./date-picker";
import { TransferEnds } from "./transfer-ends";

const KINDS = [
  { value: "expense", label: "Spent" },
  { value: "income", label: "Received" },
  { value: "transfer", label: "Moved" },
] as const;
const ACTION = { expense: "Add expense", income: "Add income", transfer: "Move money" } as const;

/**
 * New entry and edit (old add-transaction sheet): the entry panel (account and
 * date chips, big amount, what it was for), Spent / Received / Moved, the
 * category grid or From/To, and the keypad with the main button pinned below.
 */
export function EntrySheet() {
  const { id } = useLocalSearchParams<{ id?: string }>();
  const f = useEntryForm(id);
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  const settings = useSettings();
  const categories = useQuery(categoriesQuery);
  const [keypad, setKeypad] = useState(!id);
  const [picker, setPicker] = useState<"accountId" | "toAccountId" | null>(null);
  const [dating, setDating] = useState(false);
  const { values, errors } = f;
  const accountMap = new Map(f.accounts.map((a) => [a.id, a]));
  const amount = parseAmount(values.amount) ?? 0;
  const tint = values.type === "expense" ? c.expense : values.type === "income" ? c.income : c.ink;
  const sign = values.type === "expense" ? "−" : values.type === "income" ? "+" : "";
  const today = localDate();

  if (f.accountsLoaded && f.accounts.length === 0) {
    return (
      <View style={[styles.fill, styles.pad, { backgroundColor: c.bg }]}>
        <EmptyState icon={Wallet} title="Add an account first" body="Every payment comes out of an account. Add one on the Accounts tab." action={<Button label="Go to Accounts" onPress={() => { router.back(); router.navigate("/accounts"); }} />} />
      </View>
    );
  }

  return (
    <View style={[styles.fill, { backgroundColor: c.bg }]}>
      <View style={styles.header}>
        <Button variant="text" label="Cancel" onPress={() => router.back()} />
        <Text variant="headline">{f.editing ? "Edit entry" : "New entry"}</Text>
        {f.editing ? <Button variant="text" label="Delete" onPress={f.destroy} /> : <View style={styles.side} />}
      </View>
      <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
        <View style={styles.column}>
          <Squircle radius={radii.xl} fill={withAlpha(tint, 0.08)} style={styles.panel}>
            <View style={styles.chips}>
              {values.type === "transfer" ? null : (
                <Chip icon={<Wallet size={16} color={c.ink2} />} label={accountMap.get(values.accountId)?.name ?? "Choose account"} onPress={() => setPicker("accountId")} error={!!errors.accountId} />
              )}
              <Chip icon={<CalendarDays size={16} color={c.ink2} />} label={shortDate(values.date, today)} onPress={() => setDating(true)} />
            </View>
            <Pressable accessibilityRole="button" accessibilityLabel={`Amount ${amount ? formatMoney(amount) : "empty"}`} accessibilityHint="Shows or hides the keypad" onPress={() => setKeypad((k) => !k)}>
              <Shake trigger={f.shake}>
                <Text style={[moneyText(56, 700), styles.amount, { color: values.amount ? tint : c.ink3 }]} numberOfLines={1} adjustsFontSizeToFit>
                  {values.amount ? `${sign}${formatMoney(amount, { whole: !values.amount.includes(".") }).replace(/\.00$/, "")}` : formatMoney(0, { whole: true })}
                </Text>
              </Shake>
            </Pressable>
            {errors.amount ? (
              <Text variant="footnote" tone="expense" style={styles.center} accessibilityLiveRegion="polite">
                {errors.amount}
              </Text>
            ) : null}
            <View style={[styles.divider, { backgroundColor: c.line2 }]} />
            <TextInput
              value={values.payee}
              onChangeText={(t) => f.set("payee", t)}
              onFocus={() => setKeypad(false)}
              placeholder={values.type === "transfer" ? "Note (optional)" : "What was it for?"}
              placeholderTextColor={c.ink3}
              maxLength={100}
              accessibilityLabel="What was it for?"
              underlineColorAndroid="transparent"
              style={[textStyle("body"), styles.note, { color: c.ink }]}
            />
          </Squircle>

          <SegmentedControl options={KINDS} value={values.type} onChange={(t) => f.set("type", t)} />

          {values.type === "transfer" ? (
            <TransferEnds
              accounts={accountMap}
              from={values.accountId}
              to={values.toAccountId}
              onPick={setPicker}
              onSwap={() => f.pickAccount("accountId", values.toAccountId)}
              error={errors.toAccountId}
            />
          ) : (
            <CategoryPickerGrid categories={pickable(categories.data ?? [], values.type)} value={values.categoryId} onChange={(v) => f.set("categoryId", v)} error={errors.categoryId} />
          )}
          <InlineMessage warn message={errors.form} />
        </View>
      </ScrollView>

      <View style={[styles.pinned, styles.column, { paddingBottom: Math.max(insets.bottom, space.gutter) }]}>
        {keypad ? <AmountKeypad onKey={f.key} onClear={f.clearAmount} /> : null}
        <Button
          label={f.done ? "Saved" : f.editing ? "Save changes" : ACTION[values.type]}
          loading={f.saving}
          disabled={f.done || f.loadingEdit}
          icon={f.done ? <Check size={18} color={c.onPrimary} /> : undefined}
          onPress={() => void f.save()}
        />
      </View>

      <AccountPicker
        open={!!picker}
        title={picker === "toAccountId" ? "Move to" : values.type === "transfer" ? "Move from" : "Account"}
        accounts={f.accounts}
        value={picker ? values[picker] : ""}
        onPick={(accountId) => picker && f.pickAccount(picker, accountId)}
        onClose={() => setPicker(null)}
      />
      <DatePicker open={dating} value={values.date} weekStartsOn={settings.weekStartsOn} onPick={(d) => f.set("date", d)} onClose={() => setDating(false)} />
    </View>
  );
}

function Chip({ icon, label, onPress, error = false }: { icon: React.ReactNode; label: string; onPress: () => void; error?: boolean }) {
  const { c } = useTheme();
  return (
    <Pressable accessibilityRole="button" onPress={onPress} style={[styles.chip, { backgroundColor: c.card, borderColor: error ? c.expense : c.line2 }]}>
      {icon}
      <Text variant="footnote" numberOfLines={1}>
        {label}
      </Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  pad: { padding: space.gutter, justifyContent: "center" },
  header: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingHorizontal: space.s, paddingTop: space.m },
  side: { width: 72 },
  content: { paddingBottom: space.l },
  column: { width: "100%", maxWidth: layout.sheetMaxWidth, alignSelf: "center", paddingHorizontal: space.gutter, gap: space.l },
  panel: { padding: space.gutter, gap: space.s },
  chips: { flexDirection: "row", flexWrap: "wrap", gap: space.s },
  chip: { flexDirection: "row", alignItems: "center", gap: space.xs, minHeight: 36, paddingHorizontal: space.m, borderRadius: radii.pill, borderWidth: StyleSheet.hairlineWidth, maxWidth: "100%" },
  amount: { textAlign: "center", paddingVertical: space.s },
  center: { textAlign: "center" },
  divider: { height: StyleSheet.hairlineWidth },
  note: { minHeight: 44, paddingVertical: space.s },
  pinned: { paddingTop: space.s, gap: space.s },
});
