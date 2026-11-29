import { Plus } from "lucide-react-native";
import type { ReactNode } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import { GroupedSection as Section } from "@/components/ui/grouped-section";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";

/** Accounts' groups ("What you own", "What you owe"): the shared GroupedSection ending in the old _AddRow. */
export function GroupedSection({ title, children, addLabel, onAdd }: { title?: string; children: ReactNode; addLabel?: string; onAdd?: () => void }) {
  const { c } = useTheme();
  return (
    <Section title={title}>
      {children}
      {addLabel && onAdd ? (
        <Pressable accessibilityRole="button" onPress={onAdd} style={({ pressed }) => [styles.add, pressed && { backgroundColor: c.card2 }]}>
          <View style={[styles.addIcon, { borderColor: withAlpha(c.link, 0.5) }]}>
            <Plus size={16} color={c.link} />
          </View>
          <Text style={[textStyle("label"), { color: c.link }]}>{addLabel}</Text>
        </Pressable>
      ) : null}
    </Section>
  );
}

const styles = StyleSheet.create({
  add: { flexDirection: "row", alignItems: "center", gap: 14, minHeight: 52, paddingHorizontal: 16, paddingVertical: 8 },
  addIcon: { width: 32, height: 32, borderRadius: 16, borderWidth: 1, alignItems: "center", justifyContent: "center" },
});
