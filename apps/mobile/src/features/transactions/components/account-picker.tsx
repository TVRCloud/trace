import { type Account, accountOwes } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { Check } from "lucide-react-native";
import { FlatList, Pressable, StyleSheet, View, useWindowDimensions } from "react-native";
import { ACCOUNT_ICONS, accountHex } from "@/components/brand/account-visuals";
import { AppSheet } from "@/components/ui/app-sheet";
import { RowIcon } from "@/components/ui/row-icon";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";

/** Pick an account in the app sheet: tinted type icon, name and balance; the chosen one ticked. */
export function AccountPicker({ open, title, accounts, value, onPick, onClose }: { open: boolean; title: string; accounts: Account[]; value: string; onPick: (id: string) => void; onClose: () => void }) {
  const { c } = useTheme();
  const { height } = useWindowDimensions();
  return (
    <AppSheet open={open} onClose={onClose} title={title} size="content">
      <FlatList
        style={{ maxHeight: height * 0.7 }}
        data={accounts}
        keyExtractor={(a) => a.id}
        renderItem={({ item }) => {
          const owes = accountOwes(item);
          return (
            <Pressable
              accessibilityRole="radio"
              accessibilityState={{ checked: item.id === value }}
              onPress={() => {
                Haptics.select();
                onPick(item.id);
                onClose();
              }}
              style={({ pressed }) => [styles.row, pressed && { backgroundColor: c.card2 }]}
            >
              <RowIcon icon={ACCOUNT_ICONS[item.type]} color={accountHex(item)} />
              <View style={styles.fill}>
                <Text variant="body">{item.name}</Text>
                <Text variant="footnote" tone="ink3">
                  {owes ? "Owed " : ""}
                  {formatMoney(owes ? Math.abs(item.balance) : item.balance)}
                </Text>
              </View>
              {item.id === value ? <Check size={20} color={c.link} /> : null}
            </Pressable>
          );
        }}
      />
    </AppSheet>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  row: { flexDirection: "row", alignItems: "center", gap: 14, minHeight: 60, paddingHorizontal: 16, paddingVertical: 10 },
});
