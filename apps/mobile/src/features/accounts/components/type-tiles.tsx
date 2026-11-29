import { ACCOUNT_TYPES, ACCOUNT_TYPE_LABELS, type AccountType } from "@trace/shared/accounts";
import { radii, space } from "@trace/ui-tokens";
import { Pressable, StyleSheet, View, useWindowDimensions } from "react-native";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { ACCOUNT_ICONS } from "@/components/brand/account-visuals";

/** Type tiles (old sheet): three across, two at large text. */
export function TypeTiles({ value, onChange }: { value: AccountType; onChange: (type: AccountType) => void }) {
  const { c } = useTheme();
  const { fontScale } = useWindowDimensions();
  const columns = fontScale > 1.3 ? 2 : 3;
  return (
    <View style={styles.wrap}>
      <Text variant="subhead" tone="ink2">
        Type
      </Text>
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
              <Squircle radius={radii.md} fill={c.card2} stroke={selected ? c.hero : c.card2} strokeWidth={selected ? 1.5 : 1} style={styles.tile}>
                <Icon size={20} color={selected ? c.link : c.ink2} />
                <Text variant="footnote" numberOfLines={2}>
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
  tile: { minHeight: 76, padding: space.m, gap: space.s, justifyContent: "space-between" },
});
