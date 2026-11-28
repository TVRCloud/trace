import { radii, space } from "@trace/ui-tokens";
import { passwordChecks } from "@trace/shared";
import { Check, Circle } from "lucide-react-native";
import { StyleSheet, View } from "react-native";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";

/** The password rules, visible before submitting and ticked live as you type. */
export function PasswordChecklist({ password, email }: { password: string; email: string }) {
  const { c } = useTheme();
  const checks = passwordChecks(password, email);
  return (
    <Squircle radius={radii.md} fill={c.card} style={styles.box} accessibilityLabel="Password requirements">
      {checks.map((check) => (
        <View key={check.id} style={styles.row} accessible accessibilityLabel={`${check.label}: ${check.met ? "done" : "not yet"}`}>
          <View style={[styles.mark, { backgroundColor: check.met ? c.income : "transparent", borderColor: check.met ? c.income : c.line }]}>
            {check.met ? <Check size={12} color={c.onPrimary} strokeWidth={3} /> : <Circle size={0} color="transparent" />}
          </View>
          <Text variant="footnote" tone={check.met ? "ink" : "ink2"}>
            {check.label}
          </Text>
        </View>
      ))}
    </Squircle>
  );
}

const styles = StyleSheet.create({
  box: { paddingHorizontal: space.gutter, paddingVertical: space.m, gap: space.s },
  row: { flexDirection: "row", alignItems: "center", gap: space.s },
  mark: { width: 18, height: 18, borderRadius: 9, borderWidth: 1.5, alignItems: "center", justifyContent: "center" },
});
