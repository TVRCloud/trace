import { Delete } from "lucide-react-native";
import { Pressable, StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { moneyText } from "@/theme/typography";
import { Text } from "./text";

const KEYS = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "back"] as const;

/** The amount pad (old AmountKeypad): 3×4 keys 50 tall, radius 18, card2, 20/600 digits, a tick per press. Long press ⌫ clears. */
export function AmountKeypad({ onKey, onClear }: { onKey: (key: string) => void; onClear: () => void }) {
  const { c } = useTheme();
  return (
    <View style={styles.grid}>
      {KEYS.map((key) => (
        <View key={key} style={styles.cell}>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={key === "back" ? "Delete" : key === "." ? "Point" : key}
            onPress={() => {
              Haptics.select();
              onKey(key);
            }}
            onLongPress={key === "back" ? onClear : undefined}
            style={({ pressed }) => [styles.key, { backgroundColor: c.card2, transform: [{ scale: pressed ? 0.9 : 1 }] }]}
          >
            {key === "back" ? <Delete size={20} color={c.ink} /> : <Text style={[moneyText(20, 600), { color: c.ink }]}>{key}</Text>}
          </Pressable>
        </View>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  grid: { flexDirection: "row", flexWrap: "wrap", marginHorizontal: -4 },
  cell: { width: "33.333%", padding: 4 },
  key: { height: 50, borderRadius: 18, alignItems: "center", justifyContent: "center" },
});
