import type { AccountFormValues, FormErrors } from "@trace/shared/account-form";
import { CARD_NETWORKS, CARD_NETWORK_LABELS } from "@trace/shared/accounts";
import { radii, space } from "@trace/ui-tokens";
import { Pressable, StyleSheet, View } from "react-native";
import { TextField } from "@/components/ui/text-field";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { withAlpha } from "@/utils/with-alpha";

type Props = {
  values: AccountFormValues;
  errors: FormErrors;
  set: <K extends keyof AccountFormValues>(key: K, value: AccountFormValues[K]) => void;
};

const digits = (text: string, max: number) => text.replace(/\D/g, "").slice(0, max);

/** Credit card fields (old sheet's "Card"): network pills, name on card, last 4, limit, bill and due day side by side. */
export function CardDetailFields({ values, errors, set }: Props) {
  const { c } = useTheme();
  return (
    <View style={styles.wrap}>
      <Text variant="headline" accessibilityRole="header">
        Card
      </Text>
      <View accessibilityRole="radiogroup" accessibilityLabel="Network" style={styles.pills}>
        {CARD_NETWORKS.map((network) => {
          const selected = values.network === network;
          return (
            <Pressable
              key={network}
              accessibilityRole="radio"
              accessibilityState={{ checked: selected }}
              onPress={() => {
                Haptics.select();
                set("network", selected ? null : network);
              }}
              style={[styles.pill, { backgroundColor: selected ? withAlpha(c.link, 0.16) : c.card2, borderColor: selected ? c.link : "transparent" }]}
            >
              <Text variant="label" style={{ color: selected ? c.link : c.ink }}>
                {CARD_NETWORK_LABELS[network]}
              </Text>
            </Pressable>
          );
        })}
      </View>
      <TextField
        label="Name on card"
        value={values.nameOnCard}
        maxLength={60}
        autoCapitalize="characters"
        autoComplete="cc-name"
        onChangeText={(t) => set("nameOnCard", t)}
        error={errors.nameOnCard}
      />
      <TextField
        label="Last 4 digits"
        value={values.lastFour}
        keyboardType="number-pad"
        placeholder="1234"
        onChangeText={(t) => set("lastFour", digits(t, 4))}
        error={errors.lastFour}
        hint="Matches bank messages to this card"
      />
      <TextField
        label="Credit limit"
        value={values.creditLimit}
        keyboardType="decimal-pad"
        placeholder="₹ 150000"
        onChangeText={(t) => set("creditLimit", t)}
        error={errors.creditLimit}
      />
      <View style={styles.days}>
        <View style={styles.flex}>
          <TextField label="Bill day" value={values.billDay} keyboardType="number-pad" placeholder="5" onChangeText={(t) => set("billDay", digits(t, 2))} error={errors.billDay} />
        </View>
        <View style={styles.flex}>
          <TextField label="Due day" value={values.dueDay} keyboardType="number-pad" placeholder="25" onChangeText={(t) => set("dueDay", digits(t, 2))} error={errors.dueDay} />
        </View>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.m },
  pills: { flexDirection: "row", flexWrap: "wrap", gap: space.s },
  pill: { minHeight: 44, paddingHorizontal: space.gutter, borderRadius: radii.pill, borderWidth: 2, alignItems: "center", justifyContent: "center" },
  days: { flexDirection: "row", gap: space.m },
  flex: { flex: 1 },
});
