import { rowColors } from "@trace/ui-tokens";
import { Pressable, StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { textStyle } from "@/theme/typography";
import { mixHex } from "@/utils/mix-hex";
import { Text } from "@/components/ui/text";

export type EntryKind = "expense" | "income" | "transfer" | "lent";
const KINDS: { value: EntryKind; label: string }[] = [
  { value: "expense", label: "Spent" },
  { value: "income", label: "Received" },
  { value: "transfer", label: "Moved" },
  { value: "lent", label: "Lent" },
];

/** Spent / Received / Moved / Lent (old KindSwitch): 50 tall track, thumb tinted with the kind's colour, 17/700 labels. */
export function KindSwitch({ value, onChange }: { value: EntryKind; onChange: (k: EntryKind) => void }) {
  const { c, dark } = useTheme();
  const tint = (k: EntryKind) => (k === "expense" ? c.expense : k === "income" ? c.income : k === "transfer" ? rowColors.graphite : c.hero);
  const on = (k: EntryKind) => (k === "transfer" ? c.ink : k === "lent" ? c.link : tint(k));
  return (
    <View accessibilityRole="radiogroup" style={[styles.track, { backgroundColor: dark ? c.bg : c.card2 }]}>
      {KINDS.map((k) => {
        const selected = k.value === value;
        const thumb = mixHex(dark ? c.card2 : c.card, tint(k.value).slice(0, 7), dark ? 0.2 : 0.14);
        return (
          <Pressable
            key={k.value}
            accessibilityRole="radio"
            accessibilityState={{ checked: selected }}
            onPress={() => {
              if (!selected) Haptics.select();
              onChange(k.value);
            }}
            style={[styles.segment, selected && { backgroundColor: thumb }, selected && !dark && styles.shadow]}
          >
            <Text style={[textStyle("label"), styles.label, { color: selected ? on(k.value) : c.ink2 }]} numberOfLines={1} adjustsFontSizeToFit>
              {k.label}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  track: { flexDirection: "row", padding: 3, borderRadius: 999 },
  segment: { flex: 1, minHeight: 44, padding: 4, borderRadius: 999, alignItems: "center", justifyContent: "center" },
  label: { fontFamily: "Inter-Bold" },
  shadow: { shadowColor: "#000000", shadowOpacity: 0.06, shadowRadius: 12, shadowOffset: { width: 0, height: 2 }, elevation: 1 },
});
