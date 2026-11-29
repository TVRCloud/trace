import { ACCOUNT_NAME_MAX, ACCOUNT_TYPE_LABELS } from "@trace/shared/accounts";
import { parseAmount } from "@trace/shared/money";
import { layout, space } from "@trace/ui-tokens";
import { router, useLocalSearchParams } from "expo-router";
import { Check } from "lucide-react-native";
import { KeyboardAvoidingView, Platform, Pressable, ScrollView, StyleSheet, View } from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/ui/inline-message";
import { TextField } from "@/components/ui/text-field";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { useAccountSheet } from "../hooks/use-account-sheet";
import { CardDetailFields } from "./card-detail-fields";
import { AccountCard } from "@/components/brand/account-card";
import { Swatches } from "./swatches";
import { TypeTiles } from "./type-tiles";

/**
 * Add or edit an account (old account sheet, a form sheet over the tabs):
 * live card preview with a coloured glow, then name, type, colour, starting
 * balance, card details or bank-message digits; archive, restore or delete
 * when editing. The main button stays above the keyboard.
 */
export function AccountSheet() {
  const params = useLocalSearchParams<{ id?: string; type?: string }>();
  const sheet = useAccountSheet(params);
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  const { values, errors, set, account } = sheet;
  const isCard = values.type === "credit_card";
  const archived = !!account?.archivedAt;
  const typed = parseAmount(values.balance) ?? 0;
  const preview = {
    name: values.name,
    type: values.type,
    color: values.color,
    balance: isCard ? -typed : typed,
    card: isCard ? { network: values.network, nameOnCard: values.nameOnCard || null, lastFour: values.lastFour || null, creditLimit: null, billDay: null, dueDay: null } : null,
    matchDigits: values.matchDigits.split(/[\s,]+/).filter((d) => d.length === 4),
  };
  const title = account ? (archived ? "Archived account" : "Edit account") : "New account";
  const disabled = account ? !sheet.dirty : values.name.trim() === "";

  return (
    <View style={[styles.fill, { backgroundColor: c.bg }]}>
      <View style={styles.header}>
        <Pressable accessibilityRole="button" onPress={() => router.back()} hitSlop={8} style={styles.headerSide}>
          <Text variant="body" tone="link">
            Cancel
          </Text>
        </Pressable>
        <Text variant="headline" accessibilityRole="header">
          {title}
        </Text>
        <View style={styles.headerSide} />
      </View>
      <KeyboardAvoidingView style={styles.fill} behavior={Platform.OS === "ios" ? "padding" : undefined}>
        <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
          <View style={styles.column}>
            <View style={[styles.preview, { shadowColor: preview.color ? undefined : c.ink }]}>
              <AccountCard account={preview} />
            </View>
            <InlineMessage warn message={sheet.formError} />
            <TextField
              label="Name"
              value={values.name}
              maxLength={ACCOUNT_NAME_MAX}
              autoCapitalize="words"
              autoFocus={!account}
              placeholder={isCard ? "HDFC Regalia" : "SBI savings"}
              onChangeText={(t) => set("name", t)}
              error={errors.name}
              editable={!archived}
            />
            {account ? (
              <View style={styles.fixedType}>
                <Text variant="subhead" tone="ink2">
                  Type
                </Text>
                <Text variant="body">{ACCOUNT_TYPE_LABELS[values.type]}</Text>
                <Text variant="footnote" tone="ink3">
                  The type is fixed once an account is created.
                </Text>
              </View>
            ) : (
              <TypeTiles value={values.type} onChange={(t) => set("type", t)} />
            )}
            <Swatches value={values.color} onChange={(color) => set("color", color)} />
            <TextField
              label={isCard ? "Amount owed at the start" : "Starting balance"}
              value={values.balance}
              keyboardType="numbers-and-punctuation"
              placeholder="₹ 0"
              onChangeText={(t) => set("balance", t)}
              error={errors.balance}
              hint={isCard ? "What you owe on the card before the transactions you'll add here." : "What's in it before the transactions you'll add here."}
            />
            {isCard ? (
              <CardDetailFields values={values} errors={errors} set={set} />
            ) : (
              <TextField
                label="Last 4 digits in bank messages"
                value={values.matchDigits}
                keyboardType="numbers-and-punctuation"
                placeholder="1234"
                onChangeText={(t) => set("matchDigits", t.replace(/[^\d,\s]/g, ""))}
                error={errors.matchDigits}
                hint="Optional. Matches captured messages to this account"
              />
            )}
            {account && !archived ? (
              <View style={styles.danger}>
                <Button variant="text" label="Archive account" onPress={sheet.archive} />
                {account.hasTransactions ? null : <Button variant="text" label="Delete account" onPress={sheet.remove} />}
                <Text variant="footnote" tone="ink3" style={styles.center}>
                  The balance changes through transactions; the starting balance is the only figure you set here.
                </Text>
              </View>
            ) : null}
          </View>
        </ScrollView>
        <View style={[styles.actions, styles.column, { paddingBottom: Math.max(insets.bottom, space.gutter) }]}>
          {archived ? (
            <Button label="Restore account" onPress={sheet.restore} />
          ) : (
            <Button
              label={sheet.done ? "Saved" : account ? "Save changes" : "Create account"}
              loading={sheet.saving}
              disabled={disabled || sheet.done}
              icon={sheet.done ? <Check size={18} color={c.onPrimary} /> : undefined}
              onPress={() => void sheet.submit()}
            />
          )}
        </View>
      </KeyboardAvoidingView>
    </View>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  header: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingHorizontal: space.gutter, paddingTop: space.l, paddingBottom: space.s },
  headerSide: { minWidth: 64, minHeight: 44, justifyContent: "center" },
  content: { paddingBottom: space.l },
  column: { width: "100%", maxWidth: layout.sheetMaxWidth, alignSelf: "center", paddingHorizontal: space.gutter, gap: space.l },
  preview: { width: "83%", alignSelf: "center", marginVertical: space.m, shadowOpacity: 0.35, shadowRadius: 28, shadowOffset: { width: 0, height: 16 }, elevation: 12 },
  fixedType: { gap: 2 },
  danger: { alignItems: "center", gap: space.xs },
  center: { textAlign: "center" },
  actions: { paddingTop: space.s },
});
