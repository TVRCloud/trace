import { layout, radii, space } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { KeyboardAvoidingView, Platform, ScrollView, StyleSheet, View } from "react-native";
import { SafeAreaView, useSafeAreaInsets } from "react-native-safe-area-context";
import { PinnedActions } from "@/components/layout/pinned-actions";
import { Squircle } from "@/components/ui/squircle";
import { useTheme } from "@/hooks/use-theme";
import { useAuthLook } from "../hooks/use-auth-look";
import { AuthBackdrop } from "./auth-backdrop";
import { AuthVisual } from "./auth-visual";

/**
 * The frame of every auth screen, in the look the auth_look app control picks
 * (ADR 0020). Each look is one mock-up, never mixed:
 * - dark (C): graphite ground with glows and a dot grid, form straight on it,
 *   main button pinned above the keyboard;
 * - sheet (D): the spend-card picture fills the top; a sheet joined to the
 *   bottom edge (rounded top, grab handle) holds the title, fields, button and
 *   mode link.
 */
export function AuthLayout({ topBar, actions, compact = false, children }: { topBar: ReactNode; actions: ReactNode; compact?: boolean; children: ReactNode }) {
  const look = useAuthLook();
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  if (look === "dark") {
    return (
      <PinnedActions background={<AuthBackdrop />} actions={actions}>
        {topBar}
        {children}
      </PinnedActions>
    );
  }
  return (
    <View style={[styles.fill, { backgroundColor: c.bg }]}>
      <SafeAreaView style={styles.fill} edges={["top"]}>
        <KeyboardAvoidingView style={styles.fill} behavior={Platform.OS === "ios" ? "padding" : undefined}>
          <ScrollView contentContainerStyle={styles.scroll} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false} bounces={false}>
            <View style={styles.top}>{topBar}</View>
            <View style={styles.visual}>
              <AuthVisual compact={compact} />
            </View>
            {/* The squircle runs past the bottom edge, so only its top corners show. */}
            <Squircle
              radius={radii.xl}
              fill={c.card}
              style={[styles.sheet, { paddingBottom: space.m + insets.bottom + radii.xl, marginBottom: -radii.xl }]}
            >
              <View style={[styles.grab, { backgroundColor: c.card2 }]} />
              <View style={styles.column}>
                {children}
                <View style={styles.actions}>{actions}</View>
              </View>
            </Squircle>
          </ScrollView>
        </KeyboardAvoidingView>
      </SafeAreaView>
    </View>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  scroll: { flexGrow: 1 },
  top: { paddingHorizontal: space.gutter },
  visual: { flex: 1, minHeight: 200, justifyContent: "center" },
  sheet: { paddingHorizontal: space.gutter + 4, paddingTop: space.m },
  grab: { width: 36, height: 4, borderRadius: 2, alignSelf: "center", marginBottom: space.m },
  column: { width: "100%", maxWidth: layout.sheetMaxWidth, alignSelf: "center" },
  actions: { gap: space.s, marginTop: space.m },
});
