import { space } from "@trace/ui-tokens";
import { StyleSheet, View } from "react-native";
import { Text } from "@/components/ui/text";
import { textStyle } from "@/theme/typography";

/** The left-aligned question or greeting at the top of the auth panel, with one line under it. */
export function AuthTitle({ title, subtitle }: { title: string; subtitle: string }) {
  return (
    <View style={styles.wrap}>
      <Text accessibilityRole="header" style={textStyle("title1")}>
        {title}
      </Text>
      <Text variant="body" tone="ink2">
        {subtitle}
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.xs, marginBottom: space.l },
});
