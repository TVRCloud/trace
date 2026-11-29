import { StyleSheet, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { moneyText, textStyle } from "@/theme/typography";
import { Text } from "./text";

/** A day or section label over a card of rows (old DayHeader): 17/600 ink2, 24 above, an optional figure on the right. */
export function DayHeader({ label, trailing, action }: { label: string; trailing?: string; action?: React.ReactNode }) {
  const { c } = useTheme();
  return (
    <View style={styles.row}>
      <Text accessibilityRole="header" style={[textStyle("headline"), { color: c.ink2 }]}>
        {label}
      </Text>
      {action ?? (trailing ? <Text style={[moneyText(13, 500), { color: c.ink3 }]}>{trailing}</Text> : null)}
    </View>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingLeft: 16, paddingRight: 16, paddingTop: 24, paddingBottom: 8 },
});
