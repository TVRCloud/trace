import { space } from "@trace/ui-tokens";
import type { LucideIcon } from "lucide-react-native";
import type { ReactNode } from "react";
import { StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { Text } from "./text";

/**
 * Empty state (old EmptyState): a 56 circle with the icon, title, message and
 * at most one action. No background of its own: put it in a Slab or card
 * where the screen needs one.
 */
export function EmptyState({ icon: Icon, title, body, action }: { icon: LucideIcon; title: string; body: string; action?: ReactNode }) {
  const { c } = useTheme();
  return (
    <View style={styles.wrap}>
      <View style={[styles.icon, { backgroundColor: c.card2 }]}>
        <Icon size={27} color={c.ink2} />
      </View>
      <Text variant="headline" style={[styles.center, styles.title]}>
        {title}
      </Text>
      <Text variant="bodySm" tone="ink2" style={[styles.center, styles.body]}>
        {body}
      </Text>
      {action ? <View style={styles.action}>{action}</View> : null}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { paddingVertical: space.xl, paddingHorizontal: space.l, alignItems: "center" },
  icon: { width: 56, height: 56, borderRadius: 28, alignItems: "center", justifyContent: "center" },
  center: { textAlign: "center" },
  title: { marginTop: space.m },
  body: { marginTop: space.xs },
  action: { marginTop: space.gutter, alignSelf: "stretch" },
});
