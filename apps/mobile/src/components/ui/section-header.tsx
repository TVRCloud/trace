import { StyleSheet, View } from "react-native";
import { Text } from "./text";
import { Button } from "./button";

/** A section title over a list or tiles (old SectionHeader): title3, 24 above and 8 below, an optional "See all". */
export function SectionHeader({ title, action, onAction }: { title: string; action?: string; onAction?: () => void }) {
  return (
    <View style={styles.row}>
      <Text variant="title3" accessibilityRole="header" style={styles.title}>
        {title}
      </Text>
      {action && onAction ? <Button variant="text" label={action} onPress={onAction} /> : null}
    </View>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingLeft: 4, paddingTop: 24, paddingBottom: 8, minHeight: 44 },
  title: { flexShrink: 1 },
});
