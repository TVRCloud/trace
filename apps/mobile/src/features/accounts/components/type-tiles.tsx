import { ACCOUNT_TYPES, ACCOUNT_TYPE_COLORS, ACCOUNT_TYPE_LABELS, type AccountType } from "@trace/shared/accounts";
import { radii, rowColors, space } from "@trace/ui-tokens";
import { Pressable, StyleSheet, View, useWindowDimensions } from "react-native";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { ACCOUNT_ICONS } from "@/components/brand/account-visuals";
import { withAlpha } from "@/utils/with-alpha";

/** Type tiles (old sheet): three across, two at large text. */
export function TypeTiles({ value, onChange }: { value: AccountType; onChange: (type: AccountType) => void }) {
  const { c, dark } = useTheme();
  const { fontScale } = useWindowDimensions();
  const columns = fontScale > 1.3 ? 2 : 3;
  return (
    <View style={styles.wrap}>
      <Text variant="subhead">Type</Text>
      <View accessibilityRole="radiogroup" style={styles.grid}>
        {ACCOUNT_TYPES.map((type) => {
          const Icon = ACCOUNT_ICONS[type];
          const selected = type === value;
          return (
            <Pressable
              key={type}
              accessibilityRole="radio"
              accessibilityState={{ checked: selected }}
              accessibilityLabel={ACCOUNT_TYPE_LABELS[type]}
              onPress={() => {
                Haptics.select();
                onChange(type);
              }}
              style={{ width: `${100 / columns}%`, padding: space.xs }}
            >
              <Squircle
                radius={radii.md}
                fill={selected ? withAlpha(rowColors[ACCOUNT_TYPE_COLORS[type]], dark ? 0.22 : 0.14) : c.card2}
                stroke={selected ? rowColors[ACCOUNT_TYPE_COLORS[type]] : c.card2}
                strokeWidth={2}
                style={styles.tile}
              >
                <Icon size={24} color={selected ? rowColors[ACCOUNT_TYPE_COLORS[type]] : c.ink2} />
                <Text variant="caption" tone={selected ? "ink" : "ink2"} numberOfLines={2} style={styles.center}>
                  {ACCOUNT_TYPE_LABELS[type]}
                </Text>
              </Squircle>
            </Pressable>
          );
        })}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s },
  grid: { flexDirection: "row", flexWrap: "wrap", marginHorizontal: -space.xs },
  // Old type tile: padding 12 × 8, radius 18, icon 24, 6 gap, 13/500 label; chosen = tinted with a 2px border.
  tile: { minHeight: 76, paddingVertical: 12, paddingHorizontal: 8, gap: 6, alignItems: "center", justifyContent: "center" },
  center: { textAlign: "center" },
});
