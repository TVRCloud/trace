import type { Account } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { ArrowUpDown, ChevronsUpDown, Wallet } from "lucide-react-native";
import { useState } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import Animated, { useAnimatedStyle, withTiming } from "react-native-reanimated";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { textStyle } from "@/theme/typography";

/** From and To stacked (old TransferEnds): radius 18 cards, the swap button over the gap turning half a circle each time. */
export function TransferEnds({
  accounts,
  from,
  to,
  onPick,
  onSwap,
  error,
}: {
  accounts: Map<string, Account>;
  from: string;
  to: string;
  onPick: (end: "accountId" | "toAccountId") => void;
  onSwap: () => void;
  error?: string;
}) {
  const { c, dark } = useTheme();
  const [turns, setTurns] = useState(0);
  const spin = useAnimatedStyle(() => ({ transform: [{ rotate: withTiming(`${turns * 180}deg`, { duration: 260 }) }] }));
  const card = (label: string, id: string, end: "accountId" | "toAccountId") => {
    const account = accounts.get(id);
    return (
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`${label}: ${account?.name ?? "choose account"}`}
        onPress={() => onPick(end)}
        style={({ pressed }) => [styles.card, { backgroundColor: dark ? c.card2 : c.card, borderColor: end === "toAccountId" && error ? c.expense : c.line2, transform: [{ scale: pressed ? 0.98 : 1 }] }]}
      >
        <Wallet size={20} color={c.ink2} />
        <View style={styles.flex}>
          <Text variant="footnote" tone="ink3">
            {label}
          </Text>
          <View style={styles.nameRow}>
            <Text style={[textStyle("subhead"), { color: c.ink, flexShrink: 1 }]} numberOfLines={1}>
              {account?.name ?? "Choose account"}
            </Text>
            {account ? (
              <Text variant="footnote" tone="ink3">
                {formatMoney(account.balance)}
              </Text>
            ) : null}
          </View>
        </View>
        <ChevronsUpDown size={16} color={c.ink3} />
      </Pressable>
    );
  };
  return (
    <View>
      <View style={styles.stack}>
        {card("From", from, "accountId")}
        {card("To", to, "toAccountId")}
        <View style={styles.swapLayer} pointerEvents="box-none">
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Swap accounts"
            onPress={() => {
              Haptics.select();
              setTurns((t) => t + 1);
              onSwap();
            }}
            style={styles.swapTap}
          >
            <View style={[styles.swap, { backgroundColor: c.bg, borderColor: c.line2 }]}>
              <Animated.View style={spin}>
                <ArrowUpDown size={18} color={c.ink} />
              </Animated.View>
            </View>
          </Pressable>
        </View>
      </View>
      {error ? (
        <Text variant="footnote" tone="expense" style={{ marginTop: 8 }}>
          {error}
        </Text>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  stack: { gap: 8 },
  card: { flexDirection: "row", alignItems: "center", gap: 12, paddingHorizontal: 16, paddingVertical: 10, borderRadius: 18, borderWidth: 1, minHeight: 60 },
  flex: { flex: 1 },
  nameRow: { flexDirection: "row", alignItems: "baseline", gap: 8 },
  swapLayer: { position: "absolute", top: 0, bottom: 0, right: 56, justifyContent: "center" },
  swapTap: { width: 44, height: 44, alignItems: "center", justifyContent: "center" },
  swap: { width: 36, height: 36, borderRadius: 18, borderWidth: 1, alignItems: "center", justifyContent: "center" },
});
