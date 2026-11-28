import { radii, space } from "@trace/ui-tokens";
import { Delete } from "lucide-react-native";
import { Pressable, StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { textStyle } from "@/theme/typography";
import { Squircle } from "./squircle";
import { Text } from "./text";

const KEYS = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "back"] as const;

/** The amount pad (old AmountKeypad): 3×4 rounded keys, 1–9 . 0 ⌫, a tick on each press. Long press ⌫ clears. */
export function AmountKeypad({ onKey, onClear }: { onKey: (key: string) => void; onClear: () => void }) {
  const { c } = useTheme();
  return (
    <View style={styles.grid}>
      {KEYS.map((key) => (
        <Pressable
          key={key}
          accessibilityRole="button"
          accessibilityLabel={key === "back" ? "Delete" : key === "." ? "Point" : key}
          onPress={() => {
            Haptics.select();
            onKey(key);
          }}
          onLongPress={key === "back" ? onClear : undefined}
          style={styles.cell}
        >
          {({ pressed }) => (
            <Squircle radius={radii.md} fill={pressed ? c.line2 : c.card2} style={styles.key}>
              {key === "back" ? <Delete size={22} color={c.ink} /> : <Text style={[textStyle("title3"), { color: c.ink }]}>{key}</Text>}
            </Squircle>
          )}
        </Pressable>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  grid: { flexDirection: "row", flexWrap: "wrap", marginHorizontal: -space.xs / 2 },
  cell: { width: "33.333%", padding: space.xs / 2 },
  key: { height: 50, alignItems: "center", justifyContent: "center" },
});
