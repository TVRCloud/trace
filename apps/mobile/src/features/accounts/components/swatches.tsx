import { ACCOUNT_SWATCHES, type AccountColor } from "@trace/shared/accounts";
import { fixed, rowColors, space } from "@trace/ui-tokens";
import { Check } from "lucide-react-native";
import { Pressable, StyleSheet, View } from "react-native";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";

const NAMES: Record<(typeof ACCOUNT_SWATCHES)[number], string> = {
  blue: "Blue",
  green: "Green",
  indigo: "Indigo",
  teal: "Teal",
  amber: "Orange",
  red: "Red",
  purple: "Purple",
  pink: "Pink",
};

/** The old sheet's eight colour dots (30, 38 with a check when chosen). Tap the chosen one again for the type's colour. */
export function Swatches({ value, onChange }: { value: AccountColor | null; onChange: (color: AccountColor | null) => void }) {
  const { c } = useTheme();
  return (
    <View style={styles.wrap}>
      <Text variant="subhead">Colour</Text>
      <View accessibilityRole="radiogroup" style={styles.row}>
        {ACCOUNT_SWATCHES.map((color) => {
          const selected = color === value;
          const size = selected ? 38 : 30;
          return (
            <Pressable
              key={color}
              accessibilityRole="radio"
              accessibilityLabel={NAMES[color]}
              accessibilityState={{ checked: selected }}
              hitSlop={6}
              onPress={() => {
                Haptics.select();
                onChange(selected ? null : color);
              }}
              style={styles.slot}
            >
              <View
                style={{
                  width: size,
                  height: size,
                  borderRadius: size / 2,
                  backgroundColor: rowColors[color],
                  alignItems: "center",
                  justifyContent: "center",
                  borderWidth: selected ? 2.5 : 0,
                  borderColor: c.ink,
                  shadowColor: rowColors[color],
                  shadowOpacity: selected ? 0.5 : 0,
                  shadowRadius: 12,
                  elevation: selected ? 4 : 0,
                }}
              >
                {selected ? <Check size={18} color={fixed.white} strokeWidth={3} /> : null}
              </View>
            </Pressable>
          );
        })}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s },
  row: { flexDirection: "row", flexWrap: "wrap", alignItems: "center", gap: space.s },
  slot: { width: 44, height: 44, alignItems: "center", justifyContent: "center" },
});
