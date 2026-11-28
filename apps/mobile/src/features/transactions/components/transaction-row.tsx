import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { Transaction } from "@trace/shared/transactions";
import { space } from "@trace/ui-tokens";
import { Pressable, StyleSheet, View } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { moneyText } from "@/theme/typography";

/**
 * One transaction (old LedgerRow): 44 category token, title (what it was for,
 * else the category, else "Transfer"), "Paid · account" / "From to To", and
 * the signed amount (transfers have no sign). Tap edits.
 */
export function TransactionRow({ t, category, accounts, onPress }: { t: Transaction; category?: Category; accounts: Map<string, Account>; onPress: () => void }) {
  const { c } = useTheme();
  const from = accounts.get(t.accountId)?.name ?? "Account";
  const title = t.payee || (t.type === "transfer" ? "Transfer" : (category?.name ?? "Other"));
  const subtitle = t.type === "transfer" ? `${from} to ${accounts.get(t.toAccountId ?? "")?.name ?? "Account"}` : `${t.type === "expense" ? "Paid" : "Received"} · ${from}`;
  const amount = `${t.type === "expense" ? "−" : t.type === "income" ? "+" : ""}${formatMoney(t.amount)}`;
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={`${title}, ${subtitle}, ${amount}`} onPress={onPress} style={({ pressed }) => [styles.row, pressed && { backgroundColor: c.card2 }]}>
      <CategoryToken category={category} transfer={t.type === "transfer"} size={44} />
      <View style={styles.text}>
        <Text variant="body" numberOfLines={1} style={styles.title}>
          {title}
        </Text>
        <Text variant="footnote" tone="ink2" numberOfLines={1}>
          {subtitle}
        </Text>
      </View>
      <Text style={[moneyText(16, 600), { color: t.type === "income" ? c.income : c.ink }]}>{amount}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 64, paddingHorizontal: space.gutter, paddingVertical: space.s },
  text: { flex: 1, gap: 1 },
  title: { fontFamily: "Inter-Medium" },
});
