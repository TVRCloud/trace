import { radii, space } from "@trace/ui-tokens";
import { CircleAlert, Info } from "lucide-react-native";
import { StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { Text } from "./text";

/**
 * A calm message in the page flow (original InlineMessage): icon plus text,
 * never colour alone. `warn` uses the warm warning surface, not alarm red.
 */
export function InlineMessage({ message, warn = false }: { message?: string; warn?: boolean }) {
  const { c } = useTheme();
  if (!message) return null;
  const Icon = warn ? CircleAlert : Info;
  return (
    <View
      style={[styles.box, { backgroundColor: warn ? c.warningSurface : c.card2 }]}
      accessibilityRole={warn ? "alert" : "text"}
      accessibilityLiveRegion={warn ? "assertive" : "polite"}
    >
      <Icon size={20} color={warn ? c.onWarningSurface : c.ink2} />
      <Text variant="bodySm" style={[styles.text, { color: warn ? c.onWarningSurface : c.ink }]}>
        {message}
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  box: { flexDirection: "row", gap: space.m, alignItems: "flex-start", padding: 14, borderRadius: radii.md },
  text: { flex: 1 },
});
