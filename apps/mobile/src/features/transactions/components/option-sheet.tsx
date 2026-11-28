import { space } from "@trace/ui-tokens";
import { Check } from "lucide-react-native";
import { FlatList, Modal, Pressable, StyleSheet, View } from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { Button } from "@/components/ui/button";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";

export type Option = { value: string; label: string; detail?: string };

/** A list of choices in a sheet (account, category, dates), the chosen one ticked. */
export function OptionSheet({ open, title, options, value, onPick, onClose }: { open: boolean; title: string; options: Option[]; value: string; onPick: (value: string) => void; onClose: () => void }) {
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  return (
    <Modal visible={open} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      <View style={[styles.fill, { backgroundColor: c.bg, paddingBottom: insets.bottom }]}>
        <View style={styles.header}>
          <Text variant="headline">{title}</Text>
          <Button variant="text" label="Done" onPress={onClose} />
        </View>
        <FlatList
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
                  <Text variant="footnote" tone="ink2">
                    {item.detail}
                  </Text>
                ) : null}
              </View>
              {item.value === value ? <Check size={20} color={c.link} /> : null}
            </Pressable>
          )}
        />
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  header: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingHorizontal: space.gutter, paddingTop: space.l, paddingBottom: space.s },
  row: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 56, paddingHorizontal: space.gutter },
});
