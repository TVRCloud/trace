import { ChevronDown, type LucideIcon } from "lucide-react-native";
import { Pressable, StyleSheet } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { Text } from "./text";

/** A filter pill (old AccountPill): 36 tall, card2, leading icon, 14/600 label, down chevron. */
export function PillButton({ icon: Icon, label, onPress }: { icon: LucideIcon; label: string; onPress: () => void }) {
  const { c } = useTheme();
  return (
    <Pressable accessibilityRole="button" onPress={onPress} style={({ pressed }) => [styles.pill, { backgroundColor: c.card2, transform: [{ scale: pressed ? 0.96 : 1 }] }]}>
      <Icon size={16} color={c.ink2} />
      <Text style={[styles.label, { color: c.ink }]} numberOfLines={1}>
        {label}
      </Text>
      <ChevronDown size={20} color={c.ink2} />
    </Pressable>
  );
}

const styles = StyleSheet.create({
  pill: { flexDirection: "row", alignItems: "center", gap: 8, minHeight: 36, paddingLeft: 12, paddingRight: 8, paddingVertical: 6, borderRadius: 999, maxWidth: "100%" },
  label: { fontFamily: "Inter-SemiBold", fontSize: 14, flexShrink: 1 },
});
