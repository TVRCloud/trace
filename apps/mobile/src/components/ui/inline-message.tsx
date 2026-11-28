import { radii, space } from "@trace/ui-tokens";
import { CircleAlert, Info } from "lucide-react-native";
import { StyleSheet } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { Squircle } from "./squircle";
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
    <Squircle
      radius={radii.md}
      fill={warn ? c.warningSurface : c.card2}
      style={styles.box}
      accessibilityRole={warn ? "alert" : "text"}
      accessibilityLiveRegion={warn ? "assertive" : "polite"}
    >
      <Icon size={20} color={warn ? c.onWarningSurface : c.ink2} />
      <Text variant="bodySm" style={[styles.text, { color: warn ? c.onWarningSurface : c.ink }]}>
        {message}
      </Text>
    </Squircle>
  );
}

const styles = StyleSheet.create({
  box: { flexDirection: "row", gap: space.m, alignItems: "flex-start", padding: 14 },
  text: { flex: 1 },
});
