import { type Account, accountOwes, accountSubtitle } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { fixed, space } from "@trace/ui-tokens";
import { Pressable, StyleSheet, View, useWindowDimensions } from "react-native";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { moneyText } from "@/theme/typography";
import { ACCOUNT_ICONS, accountHex } from "@/components/brand/account-visuals";

/**
 * One account (old _AccountRow): round tinted icon, name, type with last
 * digits, balance on the right. Owed amounts show as a positive figure: green
 * when a card is in credit, red when your own money is below zero. At large
 * text the balance drops under the subtitle. Tap edits; long press archives.
 */
export function AccountRow({
  account,
  onPress,
  onLongPress,
  trailing,
}: {
  account: Account;
  onPress: () => void;
  onLongPress?: () => void;
  trailing?: string;
}) {
  const { c } = useTheme();
  const { fontScale } = useWindowDimensions();
  const owes = accountOwes(account);
  const Icon = ACCOUNT_ICONS[account.type];
  const tone = owes && account.balance > 0 ? c.income : !owes && account.balance < 0 ? c.expense : c.ink;
  const amount = trailing ?? formatMoney(owes ? Math.abs(account.balance) : account.balance);
  const stacked = fontScale > 1.3;
  const subtitle = accountSubtitle(account);

  const balance = (
    <Text style={[moneyText(16, 600), { color: trailing ? c.ink2 : tone }]} numberOfLines={1}>
      {amount}
    </Text>
  );

  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`${account.name}, ${subtitle}, ${owes ? "owed " : ""}${amount}`}
      accessibilityHint={onLongPress ? "Opens the account. Long press to archive." : "Opens the account."}
      onPress={onPress}
      onLongPress={onLongPress}
      style={({ pressed }) => [styles.row, pressed && { backgroundColor: c.card2 }]}
    >
      <View style={[styles.icon, { backgroundColor: accountHex(account) }]}>
        <Icon size={20} color={fixed.white} strokeWidth={2.2} />
      </View>
      <View style={styles.text}>
        <Text variant="body" numberOfLines={1} style={styles.name}>
          {account.name}
        </Text>
        <Text variant="footnote" tone="ink2" numberOfLines={1}>
          {subtitle}
        </Text>
        {stacked ? balance : null}
      </View>
      {stacked ? null : balance}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 60, paddingHorizontal: space.gutter, paddingVertical: space.s },
  icon: { width: 36, height: 36, borderRadius: 18, alignItems: "center", justifyContent: "center" },
  text: { flex: 1, gap: 1 },
  name: { fontFamily: "Inter-Medium" },
});
