import { space } from "@trace/ui-tokens";
import { ChevronRight, type LucideIcon } from "lucide-react-native";
import type { ReactNode } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { RowIcon } from "./row-icon";
import { Text } from "./text";

/**
 * A row inside a GroupedSection (old ListRow): round tinted icon, title
 * (17/500), optional subtitle, optional value, chevron. Min height 52.
 */
export function ListRow({
  icon,
  tint,
  title,
  detail,
  value,
  trailing,
  destructive = false,
  chevron = true,
  onPress,
}: {
  icon?: LucideIcon;
  tint?: string;
  title: string;
  detail?: string;
  value?: string;
  trailing?: ReactNode;
  destructive?: boolean;
  chevron?: boolean;
  onPress?: () => void;
}) {
  const { c, dark } = useTheme();
  return (
    <Pressable
      accessibilityRole={onPress ? "button" : undefined}
      accessibilityLabel={[title, detail, value].filter(Boolean).join(", ")}
      onPress={onPress}
      disabled={!onPress}
      style={({ pressed }) => [styles.row, pressed && { backgroundColor: dark ? "#FFFFFF14" : "#1111130D" }]}
    >
      {icon ? <RowIcon icon={icon} color={tint ?? c.ink3} /> : null}
      <View style={styles.text}>
        <Text variant="body" numberOfLines={2} style={[styles.title, destructive && { color: c.expense, textAlign: "center" }]}>
          {title}
        </Text>
        {detail ? (
          <Text variant="footnote" tone="ink3" numberOfLines={2}>
            {detail}
          </Text>
        ) : null}
      </View>
      {value ? (
        <Text variant="body" tone="ink3" numberOfLines={1} style={styles.value}>
          {value}
        </Text>
      ) : null}
      {trailing}
      {onPress && chevron && !destructive ? <ChevronRight size={22} color={c.ink3} /> : null}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", gap: 14, minHeight: 52, paddingHorizontal: space.gutter, paddingVertical: space.s },
  text: { flex: 1, gap: 2 },
  title: { fontFamily: "Inter-Medium" },
  value: { maxWidth: 180 },
});
