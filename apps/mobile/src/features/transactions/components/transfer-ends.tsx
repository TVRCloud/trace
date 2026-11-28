import type { Account } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { radii, space } from "@trace/ui-tokens";
import { ArrowLeftRight } from "lucide-react-native";
import { useState } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import Animated, { useAnimatedStyle, withTiming } from "react-native-reanimated";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";

/** From and To cards with a swap button that turns half a circle each time (old TransferEnds). */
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
  const { c } = useTheme();
  const [turns, setTurns] = useState(0);
  const spin = useAnimatedStyle(() => ({ transform: [{ rotate: withTiming(`${turns * 180}deg`, { duration: 260 }) }] }));
  const card = (label: string, id: string, end: "accountId" | "toAccountId") => {
    const account = accounts.get(id);
    return (
      <Pressable accessibilityRole="button" accessibilityLabel={`${label}: ${account?.name ?? "choose account"}`} onPress={() => onPick(end)} style={styles.flex}>
        {({ pressed }) => (
          <Squircle radius={radii.lg} fill={pressed ? c.card2 : c.card} stroke={end === "toAccountId" && error ? c.expense : undefined} strokeWidth={1.5} style={styles.card}>
            <Text variant="caption" tone="ink2">
              {label}
            </Text>
            <Text variant="headline" numberOfLines={1}>
              {account?.name ?? "Choose account"}
            </Text>
            {account ? (
              <Text variant="footnote" tone="ink2">
                {formatMoney(account.balance)}
              </Text>
            ) : null}
          </Squircle>
        )}
      </Pressable>
    );
  };
  return (
    <View style={styles.wrap}>
      <View style={styles.row}>
        {card("From", from, "accountId")}
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Swap accounts"
          onPress={() => {
            Haptics.select();
            setTurns((t) => t + 1);
            onSwap();
          }}
          style={[styles.swap, { backgroundColor: c.card2 }]}
        >
          <Animated.View style={spin}>
            <ArrowLeftRight size={20} color={c.ink} />
          </Animated.View>
        </Pressable>
        {card("To", to, "toAccountId")}
      </View>
      {error ? (
        <Text variant="footnote" tone="expense">
          {error}
        </Text>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s },
  row: { flexDirection: "row", alignItems: "center", gap: space.s },
  flex: { flex: 1 },
  card: { padding: space.gutter, gap: 2, minHeight: 88 },
  swap: { width: 44, height: 44, borderRadius: 22, alignItems: "center", justifyContent: "center" },
});
