import { space } from "@trace/ui-tokens";
import { StyleSheet, View } from "react-native";
import { Text } from "@/components/ui/text";
import { textStyle } from "@/theme/typography";

/** The big left-aligned greeting or question on the auth screens (direction C), with one line under it. */
export function AuthTitle({ title, subtitle }: { title: string; subtitle: string }) {
  return (
    <View style={styles.wrap}>
      <Text accessibilityRole="header" style={textStyle("largeTitle", { size: 38 })}>
        {title}
      </Text>
      <Text variant="body" tone="ink2">
        {subtitle}
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s, marginTop: space.xl + space.l, marginBottom: space.l },
});
