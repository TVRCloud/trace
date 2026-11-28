import { radii, space } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { StyleSheet } from "react-native";
import { PinnedActions } from "@/components/layout/pinned-actions";
import { Squircle } from "@/components/ui/squircle";
import { useTheme } from "@/hooks/use-theme";
import { useAuthLook } from "../hooks/use-auth-look";
import { AuthBackdrop } from "./auth-backdrop";
import { AuthVisual } from "./auth-visual";

/**
 * The frame of every auth screen, in the look the auth_look app control picks
 * (ADR 0020). Each look is one mock-up, never mixed:
 * - dark (C): graphite ground with glows, form straight on it;
 * - sheet (D): the spend-card picture on top, the form in a sheet below.
 * The main button and mode link stay pinned above the keyboard in both.
 */
export function AuthLayout({ topBar, actions, compact = false, children }: { topBar: ReactNode; actions: ReactNode; compact?: boolean; children: ReactNode }) {
  const look = useAuthLook();
  const { c } = useTheme();
  if (look === "dark") {
    return (
      <PinnedActions background={<AuthBackdrop />} actions={actions}>
        {topBar}
        {children}
      </PinnedActions>
    );
  }
  return (
    <PinnedActions actions={actions}>
      {topBar}
      <AuthVisual compact={compact} />
      <Squircle radius={radii.xl} fill={c.card} stroke={c.line2} strokeWidth={1} style={styles.sheet}>
        {children}
      </Squircle>
    </PinnedActions>
  );
}

const styles = StyleSheet.create({
  sheet: { padding: space.gutter + 4, paddingTop: space.l },
});
