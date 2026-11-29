import { radii, space } from "@trace/ui-tokens";
import { Children, Fragment, type ReactNode } from "react";
import { StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { Squircle } from "./squircle";
import { Text } from "./text";

/**
 * Rows in one card (old GroupedSection): radius 26, hairline dividers
 * indented past the row icon (62 for 32 icons, 72 for 44 tokens), an
 * optional small header above and footer below.
 */
export function GroupedSection({ title, footer, indent = 62, children }: { title?: string; footer?: string; indent?: number; children: ReactNode }) {
  const { c, dark } = useTheme();
  const rows = Children.toArray(children).filter(Boolean);
  return (
    <View>
      {title ? (
        <Text variant="subhead" tone="ink2" accessibilityRole="header" style={styles.title}>
          {title}
        </Text>
      ) : null}
      <Squircle radius={radii.lg} fill={c.card} stroke={dark ? c.line2 : undefined} strokeWidth={0.8} style={styles.card}>
        {rows.map((row, i) => (
          <Fragment key={i}>
            {i > 0 ? <View style={{ height: 0.8, marginLeft: indent, backgroundColor: c.line2 }} /> : null}
            {row}
          </Fragment>
        ))}
      </Squircle>
      {footer ? (
        <Text variant="footnote" tone="ink3" style={styles.footer}>
          {footer}
        </Text>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  title: { paddingHorizontal: space.gutter, paddingTop: space.l, paddingBottom: space.s },
  card: { overflow: "hidden" },
  footer: { paddingHorizontal: space.gutter, paddingTop: space.s },
});
