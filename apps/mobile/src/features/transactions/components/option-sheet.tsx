import { Check } from "lucide-react-native";
import { FlatList, Pressable, StyleSheet, View, useWindowDimensions } from "react-native";
import { AppSheet } from "@/components/ui/app-sheet";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";

export type Option = { value: string; label: string; detail?: string };

/** A list of choices in the app sheet (account, category, dates), sized to its content; the chosen one ticked. */
export function OptionSheet({ open, title, options, value, onPick, onClose }: { open: boolean; title: string; options: Option[]; value: string; onPick: (value: string) => void; onClose: () => void }) {
  const { c } = useTheme();
  const { height } = useWindowDimensions();
  return (
    <AppSheet open={open} onClose={onClose} title={title} size="content">
      <FlatList
        style={{ maxHeight: height * 0.7 }}
        data={options}
        keyExtractor={(o) => o.value || "all"}
        renderItem={({ item }) => (
          <Pressable
            accessibilityRole="radio"
            accessibilityState={{ checked: item.value === value }}
            onPress={() => {
              Haptics.select();
              onPick(item.value);
              onClose();
            }}
            style={({ pressed }) => [styles.row, pressed && { backgroundColor: c.card2 }]}
          >
            <View style={styles.fill}>
              <Text variant="body">{item.label}</Text>
              {item.detail ? (
                <Text variant="footnote" tone="ink3">
                  {item.detail}
                </Text>
              ) : null}
            </View>
            {item.value === value ? <Check size={20} color={c.link} /> : null}
          </Pressable>
        )}
      />
    </AppSheet>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  row: { flexDirection: "row", alignItems: "center", gap: 12, minHeight: 52, paddingHorizontal: 16, paddingVertical: 8 },
});
