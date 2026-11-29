import type { Account } from "@trace/shared/accounts";
import { rowColors } from "@trace/ui-tokens";
import { ChevronRight } from "lucide-react-native";
import { useState } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import Animated, { useAnimatedStyle, withTiming } from "react-native-reanimated";
import { ACCOUNT_ICONS } from "@/components/brand/account-visuals";
import { GroupedSection } from "@/components/ui/grouped-section";
import { ListRow } from "@/components/ui/list-row";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";

/** The folded "Archived accounts" toggle (old app): 15/600 ink2 with the count, a turning chevron; open, the rows and a footer. */
export function ArchivedGroup({ accounts, onOpen, startOpen = false }: { accounts: Account[]; onOpen: (account: Account) => void; startOpen?: boolean }) {
  const { c } = useTheme();
  const [open, setOpen] = useState(startOpen);
  const chevron = useAnimatedStyle(() => ({ transform: [{ rotate: withTiming(open ? "90deg" : "0deg", { duration: 260 }) }] }));
  if (!accounts.length) return null;
  return (
    <View>
      <Pressable accessibilityRole="button" accessibilityState={{ expanded: open }} onPress={() => setOpen((v) => !v)} style={styles.toggle}>
        <Text style={[textStyle("subhead"), { color: c.ink2 }]}>Archived accounts</Text>
        <Text style={[textStyle("subhead"), { color: c.ink3 }]}>{accounts.length}</Text>
        <Animated.View style={chevron}>
          <ChevronRight size={18} color={c.ink2} />
        </Animated.View>
      </Pressable>
      {open ? (
        <GroupedSection footer="Archived accounts keep their history and do not show on Home. Open one to bring it back.">
          {accounts.map((a) => (
            <ListRow key={a.id} icon={ACCOUNT_ICONS[a.type]} tint={rowColors.graphite} title={a.name} value="Archived" onPress={() => onOpen(a)} />
          ))}
        </GroupedSection>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  toggle: { flexDirection: "row", alignItems: "center", gap: 4, minHeight: 44, paddingHorizontal: 4 },
});
