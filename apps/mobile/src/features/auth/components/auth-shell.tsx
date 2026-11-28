import { space } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { KeyboardAvoidingView, Platform, ScrollView, StyleSheet, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { BrandMark } from "@/components/brand/brand-mark";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";

/** Layout for sign-up and sign-in: the tour's header, a large title, and a keyboard-safe scrolling form. */
export function AuthShell({ title, subtitle, children }: { title: string; subtitle: string; children: ReactNode }) {
  const { c } = useTheme();
  return (
    <SafeAreaView style={[styles.fill, { backgroundColor: c.bg }]} edges={["top", "bottom"]}>
      <KeyboardAvoidingView style={styles.fill} behavior={Platform.OS === "ios" ? "padding" : undefined}>
        <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
          <View style={styles.header}>
            <BrandMark size={30} />
          </View>
          <Text variant="largeTitle" accessibilityRole="header">
            {title}
          </Text>
          <Text variant="body" tone="ink2" style={styles.subtitle}>
            {subtitle}
          </Text>
          {children}
        </ScrollView>
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  content: { flexGrow: 1, paddingHorizontal: space.gutter + 8, paddingBottom: space.l },
  header: { height: 56, justifyContent: "center", marginBottom: space.l },
  subtitle: { marginTop: space.s, marginBottom: space.xl },
});
