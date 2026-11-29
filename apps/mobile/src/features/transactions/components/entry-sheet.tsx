import { useQuery } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import { pickable } from "@trace/shared/categories";
import { formatMoney, parseAmount } from "@trace/shared/money";
import { shortDate } from "@trace/shared/transactions";
import { layout, radii } from "@trace/ui-tokens";
import { router, useLocalSearchParams } from "expo-router";
import { CalendarDays, HandCoins, NotebookPen, Wallet } from "lucide-react-native";
import { type ReactNode, useState } from "react";
import { Pressable, ScrollView, StyleSheet, TextInput, View } from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import Svg, { Defs, LinearGradient, Rect, Stop } from "react-native-svg";
import { AmountKeypad } from "@/components/ui/amount-keypad";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { InlineMessage } from "@/components/ui/inline-message";
import { Shake } from "@/components/ui/shake";
import { SheetPrimaryButton } from "@/components/ui/sheet-primary-button";
import { useLayoutSize } from "@/components/ui/squircle";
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
import { type EntryKind, KindSwitch } from "./kind-switch";
import { TransferEnds } from "./transfer-ends";

const ACTION = { expense: "Add expense", income: "Add income", transfer: "Move money" } as const;
const BUSY = { expense: "Adding…", income: "Adding…", transfer: "Moving…" } as const;

/**
 * New entry and edit (old add-transaction sheet, measured from the old app):
 * the entry panel (account and date chips, 56 amount, what it was for),
 * Spent / Received / Moved / Lent, the category grid or From/To, and the
 * keypad and main button pinned at the bottom.
 */
export function EntrySheet() {
  const { id } = useLocalSearchParams<{ id?: string }>();
  const f = useEntryForm(id);
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  const settings = useSettings();
  const categories = useQuery(categoriesQuery);
  const [keypad, setKeypad] = useState(!id);
  const [lent, setLent] = useState(false);
  const [picker, setPicker] = useState<"accountId" | "toAccountId" | null>(null);
  const [dating, setDating] = useState(false);
  const { values, errors } = f;
  const accountMap = new Map(f.accounts.map((a) => [a.id, a]));
  const amount = parseAmount(values.amount) ?? 0;
  const tint = values.type === "expense" ? c.expense : values.type === "income" ? c.income : c.ink;
  const sign = values.type === "expense" ? "−" : values.type === "income" ? "+" : "";
  const today = localDate();
  const kind: EntryKind = lent ? "lent" : values.type;

  if (f.accountsLoaded && f.accounts.length === 0) {
    return (
      <View style={[styles.fill, styles.center, { backgroundColor: c.card }]}>
        <EmptyState icon={Wallet} title="Add an account first" body="Every payment comes out of an account. Add one on the Accounts tab." action={<Button label="Go to Accounts" onPress={() => { router.back(); router.navigate("/accounts"); }} />} />
      </View>
    );
  }

  return (
    <View style={[styles.fill, { backgroundColor: c.card }]}>
      <View style={styles.header}>
        <SheetAction label="Cancel" onPress={() => router.back()} />
        <Text variant="headline" style={styles.title}>
          {f.editing ? "Edit entry" : "New entry"}
        </Text>
        {f.editing ? <SheetAction label="Delete" danger onPress={f.destroy} /> : <View style={styles.side} />}
      </View>
      <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
        <View style={styles.column}>
          <EntryPanel tint={tint}>
            <View style={styles.chips}>
              {values.type === "transfer" ? null : (
                <InfoChip icon={<Wallet size={16} color={c.ink2} />} label={accountMap.get(values.accountId)?.name ?? "Choose account"} onPress={() => setPicker("accountId")} error={!!errors.accountId} />
              )}
              <InfoChip icon={<CalendarDays size={16} color={c.ink2} />} label={shortDate(values.date, today)} onPress={() => setDating(true)} />
            </View>
            <Pressable accessibilityRole="button" accessibilityLabel={`Amount ${amount ? formatMoney(amount) : "empty"}`} accessibilityHint="Shows or hides the keypad" onPress={() => setKeypad((k) => !k)} style={styles.amountTap}>
              <Shake trigger={f.shake}>
                <View style={styles.amountRow}>
                  {values.amount && sign ? <Text style={[moneyText(56, 600), { color: tint, marginRight: 4.5 }]}>{sign}</Text> : null}
                  <Text style={[moneyText(56, 700), { color: values.amount ? tint : c.ink3 }]} numberOfLines={1} adjustsFontSizeToFit>
                    {values.amount ? `₹${Number(values.amount.split(".")[0] || 0).toLocaleString("en-IN")}${values.amount.includes(".") ? `.${values.amount.split(".")[1]}` : ""}` : "₹0"}
                  </Text>
                </View>
              </Shake>
            </Pressable>
            {errors.amount ? (
              <Text variant="footnote" tone="expense" style={styles.centerText} accessibilityLiveRegion="polite">
                {errors.amount}
              </Text>
            ) : null}
            <View style={[styles.divider, { backgroundColor: c.line }]} />
            <View style={styles.note}>
              <NotebookPen size={18} color={c.ink2} />
              <TextInput
                value={values.payee}
                onChangeText={(t) => f.set("payee", t)}
                onFocus={() => setKeypad(false)}
                placeholder={values.type === "transfer" ? "What was it for? (optional)" : "What was it for?"}
                placeholderTextColor={c.ink2}
                maxLength={100}
                accessibilityLabel="What was it for?"
                underlineColorAndroid="transparent"
                style={[textStyle("body"), styles.noteInput, { color: c.ink }]}
              />
            </View>
          </EntryPanel>

          {f.editing ? null : (
            <View style={styles.top12}>
              <KindSwitch
                value={kind}
                onChange={(k) => {
                  if (k === "lent") return setLent(true);
                  setLent(false);
                  f.set("type", k);
                }}
              />
            </View>
          )}

          <View style={styles.top24}>
            {lent ? (
              <View style={[styles.lent, { backgroundColor: withAlpha(c.hero, 0.08) }]}>
                <View style={[styles.lentIcon, { backgroundColor: withAlpha(c.hero, 0.2) }]}>
                  <HandCoins size={20} color={c.link} />
                </View>
                <Text variant="headline" style={styles.top12}>
                  Lent and borrowed is coming soon
                </Text>
                <Text variant="bodySm" tone="ink2" style={styles.top12}>
                  Keeping track of money you lend or borrow arrives with a later update. For now, record it as Spent or Received.
                </Text>
              </View>
            ) : values.type === "transfer" ? (
              <TransferEnds accounts={accountMap} from={values.accountId} to={values.toAccountId} onPick={setPicker} onSwap={() => f.pickAccount("accountId", values.toAccountId)} error={errors.toAccountId} />
            ) : (
              <CategoryPickerGrid categories={pickable(categories.data ?? [], values.type)} value={values.categoryId} onChange={(v) => f.set("categoryId", v)} error={errors.categoryId} />
            )}
          </View>
        </View>
      </ScrollView>

      <View style={[styles.pinned, styles.column, { paddingBottom: Math.max(insets.bottom, 12) }]}>
        {keypad && !lent ? <AmountKeypad onKey={f.key} onClear={f.clearAmount} /> : null}
        <InlineMessage warn message={errors.form} />
        <SheetPrimaryButton
          label={f.editing ? "Save changes" : lent ? "Coming soon" : ACTION[values.type]}
          busyLabel={f.editing ? "Saving…" : BUSY[values.type]}
          busy={f.saving}
          done={f.done}
          disabled={f.loadingEdit || lent}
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

/** The panel holding the amount (old EntryPanel): radius 26, 1px line border, a faint wash of the kind's colour at the top. */
function EntryPanel({ tint, children }: { tint: string; children: ReactNode }) {
  const { c, dark } = useTheme();
  const { size, onLayout } = useLayoutSize();
  const base = dark ? c.card2 : c.bg;
  return (
    <View onLayout={onLayout} style={[styles.panel, { borderColor: c.line, backgroundColor: base }]}>
      {size.width ? (
        <Svg style={StyleSheet.absoluteFill} width={size.width} height={size.height}>
          <Defs>
            <LinearGradient id="wash" x1="0" y1="0" x2="0" y2="1">
              <Stop offset="0" stopColor={tint.slice(0, 7)} stopOpacity={dark ? 0.07 : 0.04} />
              <Stop offset="1" stopColor={tint.slice(0, 7)} stopOpacity={0} />
            </LinearGradient>
          </Defs>
          <Rect width={size.width} height={size.height} fill="url(#wash)" />
        </Svg>
      ) : null}
      {children}
    </View>
  );
}

function InfoChip({ icon, label, onPress, error = false }: { icon: ReactNode; label: string; onPress: () => void; error?: boolean }) {
  const { c } = useTheme();
  return (
    <Pressable accessibilityRole="button" onPress={onPress} style={({ pressed }) => [styles.chip, { backgroundColor: c.card, borderColor: error ? c.expense : "transparent", transform: [{ scale: pressed ? 0.96 : 1 }] }]}>
      {icon}
      <Text style={[textStyle("label"), { color: c.ink, flexShrink: 1 }]} numberOfLines={1}>
        {label}
      </Text>
    </Pressable>
  );
}

function SheetAction({ label, onPress, danger = false }: { label: string; onPress: () => void; danger?: boolean }) {
  const { c } = useTheme();
  return (
    <Pressable accessibilityRole="button" onPress={onPress} hitSlop={6} style={styles.action}>
      <Text style={[textStyle("body"), { color: danger ? c.expense : c.ink, fontFamily: "Inter-Medium" }]}>{label}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  center: { justifyContent: "center", padding: 16 },
  header: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", height: 48, paddingHorizontal: 4, marginTop: 12 },
  title: { flex: 1, textAlign: "center" },
  side: { minWidth: 72 },
  action: { minWidth: 72, minHeight: 44, paddingHorizontal: 12, justifyContent: "center" },
  content: { paddingTop: 4, paddingBottom: 24 },
  column: { width: "100%", maxWidth: layout.sheetMaxWidth, alignSelf: "center", paddingHorizontal: 16 },
  panel: { borderRadius: radii.lg, borderWidth: 1, paddingLeft: 18, paddingTop: 12, paddingRight: 16, paddingBottom: 4, overflow: "hidden" },
  chips: { flexDirection: "row", justifyContent: "center", flexWrap: "wrap", gap: 8 },
  chip: { flexDirection: "row", alignItems: "center", gap: 8, minHeight: 44, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 999, borderWidth: 1, maxWidth: "100%" },
  amountTap: { paddingVertical: 8, paddingHorizontal: 8 },
  amountRow: { flexDirection: "row", alignItems: "center", justifyContent: "center" },
  centerText: { textAlign: "center" },
  divider: { height: 1 },
  note: { flexDirection: "row", alignItems: "center", gap: 14 },
  noteInput: { flex: 1, paddingVertical: 12, backgroundColor: "transparent" },
  top12: { marginTop: 12 },
  top24: { marginTop: 24 },
  lent: { borderRadius: radii.lg, padding: 16 },
  lentIcon: { width: 40, height: 40, borderRadius: 20, alignItems: "center", justifyContent: "center" },
  pinned: { paddingTop: 12, gap: 8 },
});

