import { radii, sizes, space } from "@trace/ui-tokens";
import { ChevronRight, type LucideIcon } from "lucide-react-native";
import { Pressable, StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { withAlpha } from "@/utils/with-alpha";
import { Text } from "./text";

/** A tappable row: round tinted icon, title, optional detail, chevron (original ListRow / RowIcon). */
export function ListRow({ icon: Icon, tint, title, detail, onPress }: { icon: LucideIcon; tint: string; title: string; detail?: string; onPress: () => void }) {
  const { c } = useTheme();
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={detail ? `${title}, ${detail}` : title}
      onPress={onPress}
      style={({ pressed }) => [styles.row, { backgroundColor: pressed ? c.card2 : c.card }]}
    >
      <View style={[styles.icon, { backgroundColor: withAlpha(tint, 0.15) }]}>
        <Icon size={20} color={tint} strokeWidth={2.2} />
      </View>
      <View style={styles.text}>
        <Text variant="headline">{title}</Text>
        {detail ? (
          <Text variant="footnote" tone="ink2">
            {detail}
          </Text>
        ) : null}
      </View>
      <ChevronRight size={20} color={c.ink3} />
    </Pressable>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", gap: space.m, padding: space.gutter, borderRadius: radii.row, minHeight: sizes.tile + space.gutter * 2 },
  icon: { width: sizes.tile, height: sizes.tile, borderRadius: sizes.tile / 2, alignItems: "center", justifyContent: "center" },
  text: { flex: 1, gap: 2 },
});
