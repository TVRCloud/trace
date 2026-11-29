import { Check } from "lucide-react-native";
import { ActivityIndicator, Pressable, StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { Text } from "./text";

/** A sheet's main button (old SheetPrimaryButton): 56 tall, stadium, primary; busy spinner; done check. */
export function SheetPrimaryButton({ label, busyLabel, busy = false, done = false, disabled = false, onPress }: { label: string; busyLabel?: string; busy?: boolean; done?: boolean; disabled?: boolean; onPress: () => void }) {
  const { c } = useTheme();
  const idle = disabled && !busy && !done;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled: idle, busy }}
      disabled={disabled || busy || done}
      onPress={onPress}
      style={({ pressed }) => [styles.button, { backgroundColor: idle ? withAlpha(c.ink.slice(0, 7), 0.08) : c.primary, transform: [{ scale: pressed ? 0.98 : 1 }] }]}
    >
      {done ? (
        <Check size={26} color={c.onPrimary} />
      ) : (
        <View style={styles.row}>
          {busy ? <ActivityIndicator size={18} color={c.onPrimary} /> : null}
          <Text style={[textStyle("label", { size: 16 }), { color: idle ? c.ink3 : c.onPrimary }]}>{busy && busyLabel ? busyLabel : label}</Text>
        </View>
      )}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  button: { height: 56, borderRadius: 999, alignItems: "center", justifyContent: "center", paddingHorizontal: 16 },
  row: { flexDirection: "row", alignItems: "center", gap: 10 },
});
