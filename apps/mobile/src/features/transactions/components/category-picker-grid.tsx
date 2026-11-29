import type { Category } from "@trace/shared/categories";
import { rowColors } from "@trace/ui-tokens";
import { router } from "expo-router";
import { Pencil } from "lucide-react-native";
import { Pressable, StyleSheet, View, useWindowDimensions } from "react-native";
import { CATEGORY_ICON_COMPONENTS } from "@/components/brand/category-token";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { withAlpha } from "@/utils/with-alpha";

/**
 * The category grid (old CategoryGrid): 4 across (3 at large text), gap 8,
 * rows 12 apart; 52 tinted circles, the chosen one stronger, ringed and a
 * little bigger; a Custom tile at the end.
 */
export function CategoryPickerGrid({ categories, value, onChange, error }: { categories: Category[]; value: string; onChange: (id: string) => void; error?: string }) {
  const { c, dark } = useTheme();
  const { fontScale } = useWindowDimensions();
  const cols = fontScale > 1.3 ? 3 : 4;
  const width = `${100 / cols}%` as const;
  const tile = (key: string, label: string, selected: boolean, tone: string, icon: React.ReactNode, onPress: () => void) => (
    <Pressable key={key} accessibilityRole="radio" accessibilityLabel={label} accessibilityState={{ checked: selected }} onPress={onPress} style={[styles.cell, { width }]}>
      {({ pressed }) => (
        <>
          <View
            style={[
              styles.circle,
              {
                backgroundColor: withAlpha(tone, selected ? (dark ? 0.34 : 0.24) : dark ? 0.18 : 0.12),
                borderColor: selected ? tone : "transparent",
                transform: [{ scale: pressed ? 0.94 : selected ? 1.06 : 1 }],
              },
            ]}
          >
            {icon}
          </View>
          <Text variant="caption2" numberOfLines={1} adjustsFontSizeToFit style={[styles.label, { color: selected ? c.ink : c.ink2, fontFamily: selected ? "Inter-Bold" : "Inter-Medium" }]}>
            {label}
          </Text>
        </>
      )}
    </Pressable>
  );
  return (
    <View>
      <View accessibilityRole="radiogroup" style={styles.grid}>
        {categories.map((cat) => {
          const tone = rowColors[cat.color];
          const Icon = CATEGORY_ICON_COMPONENTS[cat.icon];
          return tile(cat.id, cat.name, cat.id === value, tone, <Icon size={24} color={tone} />, () => {
            Haptics.select();
            onChange(cat.id);
          });
        })}
        {tile("custom", "Custom", false, c.ink2.slice(0, 7), <Pencil size={22} color={c.ink2} />, () => router.push("/categories"))}
      </View>
      {error ? (
        <Text variant="footnote" tone="expense" accessibilityLiveRegion="polite" style={{ marginTop: 8 }}>
          {error}
        </Text>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  grid: { flexDirection: "row", flexWrap: "wrap", marginHorizontal: -4, rowGap: 12 },
  cell: { alignItems: "center", paddingHorizontal: 4 },
  circle: { width: 52, height: 52, borderRadius: 26, borderWidth: 2, alignItems: "center", justifyContent: "center" },
  label: { marginTop: 6, textAlign: "center" },
});
