import { type Account, accountOwes } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { fixed, rowColors, space } from "@trace/ui-tokens";
import { Check, CreditCard, Landmark, Wallet } from "lucide-react-native";
import { FlatList, Modal, Pressable, StyleSheet, View } from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { Button } from "@/components/ui/button";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";

/** Pick an account (old account chip sheet): name, type icon and balance; the chosen one ticked. */
export function AccountPicker({
  open,
  title,
  accounts,
  value,
  onPick,
  onClose,
}: {
  open: boolean;
  title: string;
  accounts: Account[];
  value: string;
  onPick: (id: string) => void;
  onClose: () => void;
}) {
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  return (
    <Modal visible={open} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      <View style={[styles.fill, { backgroundColor: c.bg, paddingBottom: insets.bottom }]}>
        <View style={styles.header}>
          <Text variant="headline">{title}</Text>
          <Button variant="text" label="Done" onPress={onClose} />
        </View>
        <FlatList
          data={accounts}
          keyExtractor={(a) => a.id}
          renderItem={({ item }) => {
            const Icon = item.type === "credit_card" ? CreditCard : item.type === "bank" || item.type === "savings" ? Landmark : Wallet;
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
                <View style={[styles.icon, { backgroundColor: rowColors[item.color ?? "graphite"] }]}>
                  <Icon size={18} color={fixed.white} />
                </View>
                <View style={styles.fill}>
                  <Text variant="body">{item.name}</Text>
                  <Text variant="footnote" tone="ink2">
                    {owes ? "Owed " : ""}
                    {formatMoney(owes ? Math.abs(item.balance) : item.balance)}
                  </Text>
                </View>
                {item.id === value ? <Check size={20} color={c.link} /> : null}
              </Pressable>
            );
          }}
        />
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  header: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingHorizontal: space.gutter, paddingTop: space.l, paddingBottom: space.s },
  row: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 60, paddingHorizontal: space.gutter },
  icon: { width: 36, height: 36, borderRadius: 18, alignItems: "center", justifyContent: "center" },
});
