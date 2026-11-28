import { radii, space } from "@trace/ui-tokens";
import type { LucideIcon } from "lucide-react-native";
import type { ReactNode } from "react";
import { StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { Text } from "./text";

/** Empty state: what will appear here and how to make it appear, with at most one action. */
export function EmptyState({ icon: Icon, title, body, action }: { icon: LucideIcon; title: string; body: string; action?: ReactNode }) {
  const { c } = useTheme();
  return (
    <View style={[styles.card, { backgroundColor: c.card }]}>
      <View style={[styles.icon, { backgroundColor: c.card2 }]}>
        <Icon size={24} color={c.link} />
      </View>
      <Text variant="title3" style={styles.center}>
        {title}
      </Text>
      <Text variant="bodySm" tone="ink2" style={styles.center}>
        {body}
      </Text>
      {action ? <View style={styles.action}>{action}</View> : null}
    </View>
  );
}

const styles = StyleSheet.create({
  card: { borderRadius: radii.lg, padding: space.l, alignItems: "center", gap: space.s, marginTop: space.m },
  icon: { width: 56, height: 56, borderRadius: 28, alignItems: "center", justifyContent: "center", marginBottom: space.xs },
  center: { textAlign: "center" },
  action: { marginTop: space.s, alignSelf: "stretch" },
});
