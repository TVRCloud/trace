import { fixed, radii, space } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { StyleSheet } from "react-native";
import { Squircle } from "@/components/ui/squircle";
import { withAlpha } from "@/utils/with-alpha";

/** The frosted glass panel that holds the auth form over the graphite ground (directions C + D). */
export function AuthPanel({ children }: { children: ReactNode }) {
  return (
    <Squircle radius={radii.xl} fill={withAlpha(fixed.white, 0.05)} stroke={withAlpha(fixed.white, 0.1)} strokeWidth={1} style={styles.panel}>
      {children}
    </Squircle>
  );
}

const styles = StyleSheet.create({
  panel: { padding: space.gutter + 4, paddingTop: space.l },
});
