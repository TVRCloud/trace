import { radii, space } from "@trace/ui-tokens";
import { Landmark, type LucideIcon, MessageSquareLock, MonitorSmartphone } from "lucide-react-native";
import { StyleSheet, View } from "react-native";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { withAlpha } from "@/utils/with-alpha";

const POINTS: { icon: LucideIcon; text: string }[] = [
  { icon: MessageSquareLock, text: "Your messages stay on this phone. Only the transaction is kept." },
  { icon: Landmark, text: "Trace never asks for your bank login." },
  { icon: MonitorSmartphone, text: "One account for this phone and the web." },
];

/** Why it's safe, in three short rows (in place of the original Connect screen's "How it works"). */
export function TrustList() {
  const { c } = useTheme();
  return (
    <View style={styles.list}>
      <Text variant="caption" tone="ink3" style={styles.header}>
        Private by design
      </Text>
      <View style={[styles.group, { backgroundColor: c.card }]}>
        {POINTS.map((p, i) => (
          <View key={p.text} style={[styles.row, i > 0 && { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: c.line }]}>
            <View style={[styles.icon, { backgroundColor: withAlpha(c.hero, 0.14) }]}>
              <p.icon size={15} color={c.link} />
            </View>
            <Text variant="bodySm" style={styles.text}>
              {p.text}
            </Text>
          </View>
        ))}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  list: { gap: space.s, marginTop: space.xl },
  header: { paddingHorizontal: space.gutter },
  group: { borderRadius: radii.row, overflow: "hidden" },
  row: { flexDirection: "row", alignItems: "center", gap: 14, paddingHorizontal: space.gutter, paddingVertical: space.m },
  icon: { width: 26, height: 26, borderRadius: 13, alignItems: "center", justifyContent: "center" },
  text: { flex: 1 },
});
