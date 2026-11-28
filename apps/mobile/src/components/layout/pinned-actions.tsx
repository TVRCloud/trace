import { layout, space } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { KeyboardAvoidingView, Platform, ScrollView, StyleSheet, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { useTheme } from "@/hooks/use-theme";

/**
 * A scrolling form with its main button pinned at the bottom, above the
 * keyboard (original PinnedActions): the action is always one tap away and
 * never hidden by the keyboard. Content is capped on wide windows.
 */
export function PinnedActions({ children, actions, background }: { children: ReactNode; actions: ReactNode; background?: ReactNode }) {
  const { c } = useTheme();
  return (
    <View style={[styles.fill, { backgroundColor: c.bg }]}>
      {background}
      <SafeAreaView style={styles.fill} edges={["top", "bottom"]}>
        <KeyboardAvoidingView style={styles.fill} behavior={Platform.OS === "ios" ? "padding" : undefined}>
          <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false}>
            <View style={styles.column}>{children}</View>
          </ScrollView>
          <View style={[styles.actions, styles.column]}>{actions}</View>
        </KeyboardAvoidingView>
      </SafeAreaView>
    </View>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  content: { flexGrow: 1, paddingHorizontal: space.gutter, paddingBottom: space.l },
  column: { width: "100%", maxWidth: layout.sheetMaxWidth, alignSelf: "center" },
  actions: { paddingHorizontal: space.gutter, paddingTop: space.s, paddingBottom: space.m, gap: space.s },
});
