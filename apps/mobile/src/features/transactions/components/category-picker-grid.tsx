import type { Category } from "@trace/shared/categories";
import { space } from "@trace/ui-tokens";
import { router } from "expo-router";
import { Plus } from "lucide-react-native";
import { Pressable, StyleSheet, View, useWindowDimensions } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";

/** The category grid (old CategoryGrid): 4 across (3 at large text), the chosen one ringed and a touch bigger; a Custom tile at the end. */
export function CategoryPickerGrid({ categories, value, onChange, error }: { categories: Category[]; value: string; onChange: (id: string) => void; error?: string }) {
  const { c } = useTheme();
  const { fontScale } = useWindowDimensions();
  const width = `${100 / (fontScale > 1.3 ? 3 : 4)}%` as const;
  return (
    <View style={styles.wrap}>
      <View accessibilityRole="radiogroup" style={styles.grid}>
        {categories.map((cat) => {
          const on = cat.id === value;
          return (
            <Pressable
              key={cat.id}
              accessibilityRole="radio"
              accessibilityLabel={cat.name}
              accessibilityState={{ checked: on }}
              onPress={() => {
                Haptics.select();
                onChange(cat.id);
              }}
              style={[styles.cell, { width }]}
            >
              <View style={[styles.ring, { borderColor: on ? c.ink : "transparent", transform: [{ scale: on ? 1.06 : 1 }] }]}>
                <CategoryToken category={cat} size={48} />
              </View>
              <Text variant="caption" tone={on ? "ink" : "ink2"} numberOfLines={1} style={styles.label}>
                {cat.name}
              </Text>
            </Pressable>
          );
        })}
        <Pressable accessibilityRole="button" accessibilityLabel="Add a category" onPress={() => router.push("/categories")} style={[styles.cell, { width }]}>
          <View style={[styles.ring, { borderColor: "transparent" }]}>
            <View style={[styles.custom, { backgroundColor: c.card2 }]}>
              <Plus size={22} color={c.ink2} />
            </View>
          </View>
          <Text variant="caption" tone="ink2" style={styles.label}>
            Custom
          </Text>
        </Pressable>
      </View>
      {error ? (
        <Text variant="footnote" tone="expense" accessibilityLiveRegion="polite">
          {error}
        </Text>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s },
  grid: { flexDirection: "row", flexWrap: "wrap" },
  cell: { alignItems: "center", paddingVertical: space.s, gap: space.xs },
  ring: { padding: 2, borderRadius: 30, borderWidth: 2 },
  custom: { width: 48, height: 48, borderRadius: 24, alignItems: "center", justifyContent: "center" },
  label: { textAlign: "center", paddingHorizontal: 2 },
});
