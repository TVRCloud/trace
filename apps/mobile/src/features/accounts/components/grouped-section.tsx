import { radii, space } from "@trace/ui-tokens";
import { Plus } from "lucide-react-native";
import { Children, Fragment, type ReactNode } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";

/**
 * A titled card of rows with hairlines between them (old GroupedSection),
 * ending in an optional "add" row.
 */
export function GroupedSection({ title, children, addLabel, onAdd }: { title?: string; children: ReactNode; addLabel?: string; onAdd?: () => void }) {
  const { c } = useTheme();
  const rows = Children.toArray(children);
  return (
    <View style={styles.wrap}>
      {title ? (
        <Text variant="headline" accessibilityRole="header" style={styles.title}>
          {title}
        </Text>
      ) : null}
      <Squircle radius={radii.lg} fill={c.card} style={styles.card}>
        {rows.map((row, i) => (
          <Fragment key={i}>
            {i > 0 ? <View style={[styles.hairline, { backgroundColor: c.line2 }]} /> : null}
            {row}
          </Fragment>
        ))}
        {addLabel && onAdd ? (
          <>
            {rows.length ? <View style={[styles.hairline, { backgroundColor: c.line2 }]} /> : null}
            <Pressable
              accessibilityRole="button"
              onPress={onAdd}
              style={({ pressed }) => [styles.add, pressed && { backgroundColor: c.card2 }]}
            >
              <View style={[styles.addIcon, { backgroundColor: c.card2 }]}>
                <Plus size={20} color={c.link} />
              </View>
              <Text variant="body" tone="link">
                {addLabel}
              </Text>
            </Pressable>
          </>
        ) : null}
      </Squircle>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s },
  title: { paddingHorizontal: space.xs },
  card: { overflow: "hidden", paddingVertical: space.xs },
  hairline: { height: StyleSheet.hairlineWidth, marginLeft: space.gutter + 36 + space.m },
  add: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 56, paddingHorizontal: space.gutter },
  addIcon: { width: 36, height: 36, borderRadius: 18, alignItems: "center", justifyContent: "center" },
});
