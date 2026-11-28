import type { Account } from "@trace/shared/accounts";
import { radii, space } from "@trace/ui-tokens";
import { ChevronDown } from "lucide-react-native";
import { useState } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import Animated, { useAnimatedStyle, withTiming } from "react-native-reanimated";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { AccountRow } from "./account-row";
import { GroupedSection } from "./grouped-section";

/** The folded "Archived accounts" row with a count; open, it lists them (old app). Open one to bring it back. */
export function ArchivedGroup({ accounts, onOpen, startOpen = false }: { accounts: Account[]; onOpen: (account: Account) => void; startOpen?: boolean }) {
  const { c } = useTheme();
  const [open, setOpen] = useState(startOpen);
  const chevron = useAnimatedStyle(() => ({ transform: [{ rotate: withTiming(open ? "180deg" : "0deg", { duration: 200 }) }] }));
  if (!accounts.length) return null;
  return (
    <View style={styles.wrap}>
      <Pressable accessibilityRole="button" accessibilityState={{ expanded: open }} onPress={() => setOpen((v) => !v)}>
        {({ pressed }) => (
          <Squircle radius={radii.lg} fill={pressed ? c.card2 : c.card} style={styles.header}>
            <Text variant="body" style={styles.flex}>
              Archived accounts
            </Text>
            <Text variant="footnote" tone="ink2">
              {accounts.length}
            </Text>
            <Animated.View style={chevron}>
              <ChevronDown size={20} color={c.ink2} />
            </Animated.View>
          </Squircle>
        )}
      </Pressable>
      {open ? (
        <>
          <GroupedSection>
            {accounts.map((account) => (
              <AccountRow key={account.id} account={account} trailing="Archived" onPress={() => onOpen(account)} />
            ))}
          </GroupedSection>
          <Text variant="footnote" tone="ink2" style={styles.footer}>
            Archived accounts keep their history and do not show on Home. Open one to bring it back.
          </Text>
        </>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s },
  header: { flexDirection: "row", alignItems: "center", gap: space.s, minHeight: 56, paddingHorizontal: space.gutter },
  flex: { flex: 1 },
  footer: { paddingHorizontal: space.xs },
});
