import { radii, space } from "@trace/ui-tokens";
import { CircleAlert } from "lucide-react-native";
import { StyleSheet, View } from "react-native";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { withAlpha } from "@/utils/with-alpha";

/** A whole-form error: icon plus text, never colour alone; announced by TalkBack. */
export function FormAlert({ message }: { message?: string }) {
  const { c } = useTheme();
  if (!message) return null;
  return (
    <View
      style={[styles.alert, { backgroundColor: withAlpha(c.expense, 0.1) }]}
      accessibilityRole="alert"
      accessibilityLiveRegion="assertive"
    >
      <CircleAlert size={20} color={c.expense} />
      <Text variant="bodySm" style={styles.text}>
        {message}
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  alert: { flexDirection: "row", gap: space.m, alignItems: "flex-start", padding: space.gutter, borderRadius: radii.md },
  text: { flex: 1 },
});
