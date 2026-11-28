import { space } from "@trace/ui-tokens";
import { StyleSheet, View } from "react-native";
import { Text } from "@/components/ui/text";
import { textStyle } from "@/theme/typography";
import { useAuthLook } from "../hooks/use-auth-look";

/** The left-aligned greeting or question on the auth screens, with one line under it: big on the dark look, smaller in the sheet. */
export function AuthTitle({ title, subtitle }: { title: string; subtitle?: string }) {
  const dark = useAuthLook() === "dark";
  return (
    <View style={[styles.wrap, dark ? styles.dark : styles.sheet]}>
      <Text accessibilityRole="header" style={dark ? textStyle("largeTitle", { size: 38 }) : textStyle("title2", { size: 24 })}>
        {title}
      </Text>
      {subtitle ? (
        <Text variant={dark ? "body" : "bodySm"} tone="ink2">
          {subtitle}
        </Text>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s, marginBottom: space.l },
  dark: { marginTop: space.xl + space.l },
  sheet: { marginTop: 0, gap: space.xs, marginBottom: space.m },
});
