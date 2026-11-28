import { space } from "@trace/ui-tokens";
import { StyleSheet, View } from "react-native";
import { BrandMark } from "@/components/brand/brand-mark";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { Text } from "@/components/ui/text";
import { textStyle } from "@/theme/typography";

export type AuthMode = "sign-in" | "sign-up";

const COPY: Record<AuthMode, { title: string; subtitle: string }> = {
  "sign-up": { title: "Create your account", subtitle: "Free, private, and ready in a minute." },
  "sign-in": { title: "Welcome back", subtitle: "Sign in to see where your money went." },
};

/** The original Connect screen's head (centred mark, heading, one line), with the sign-in / create switch under it. */
export function AuthHeader({ mode, onModeChange }: { mode: AuthMode; onModeChange: (mode: AuthMode) => void }) {
  return (
    <View style={styles.head}>
      <BrandMark size={84} />
      <Text accessibilityRole="header" style={[textStyle("title1"), styles.center, styles.title]}>
        {COPY[mode].title}
      </Text>
      <Text variant="body" tone="ink2" style={styles.center}>
        {COPY[mode].subtitle}
      </Text>
      <View style={styles.switch}>
        <SegmentedControl
          options={[
            { value: "sign-in", label: "Sign in" },
            { value: "sign-up", label: "Create account" },
          ]}
          value={mode}
          onChange={onModeChange}
        />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  head: { alignItems: "center", paddingTop: space.m, gap: space.s },
  title: { marginTop: space.m },
  center: { textAlign: "center" },
  switch: { alignSelf: "stretch", marginTop: space.l, marginBottom: space.l },
});
