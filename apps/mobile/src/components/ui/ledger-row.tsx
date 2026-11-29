import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import { ArrowDown, type LucideIcon } from "lucide-react-native";
import { Pressable, StyleSheet, View } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { useTheme } from "@/hooks/use-theme";
import { moneyText, textStyle } from "@/theme/typography";
import { RowIcon } from "./row-icon";
import { Text } from "./text";

/**
 * One transaction (old LedgerRow + TxnRow): 44 token, 15/600 title, 13 ink3
 * subtitle, signed 15/700 amount in income or expense colour (transfers
 * plain, no sign). Padding 16 × 12; divider indent 72.
 */
export function LedgerRow({
  type,
  amount,
  title,
  subtitle,
  category,
  channelIcon,
  onPress,
}: {
  type: "expense" | "income" | "transfer";
  amount: number;
  title: string;
  subtitle: string;
  category?: Category;
  channelIcon?: LucideIcon;
  onPress?: () => void;
}) {
  const { c, dark } = useTheme();
  const tone = type === "income" ? c.income : type === "expense" ? c.expense : c.ink;
  const sign = type === "income" ? "+" : type === "expense" ? "−" : "";
  const Channel = channelIcon;
  return (
    <Pressable
      accessibilityRole={onPress ? "button" : undefined}
      accessibilityLabel={`${title}, ${subtitle}, ${sign}${formatMoney(amount)}`}
      onPress={onPress}
      disabled={!onPress}
      style={({ pressed }) => [styles.row, pressed && { backgroundColor: dark ? "#FFFFFF14" : "#1111130D" }]}
    >
      {type === "income" && !category ? <RowIcon icon={ArrowDown} color={c.income} size={44} /> : <CategoryToken category={category} transfer={type === "transfer"} size={44} />}
      <View style={styles.text}>
        <Text style={[textStyle("subhead"), { color: c.ink }]} numberOfLines={1}>
          {title}
        </Text>
        <View style={styles.sub}>
          <Text variant="footnote" tone="ink3" numberOfLines={1} style={styles.flexShrink}>
            {subtitle}
          </Text>
          {Channel ? <Channel size={13} color={c.ink3} /> : null}
        </View>
      </View>
      <Text style={[moneyText(15, 700), { color: tone }]}>
        {sign}
        {formatMoney(amount)}
      </Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", gap: 12, paddingHorizontal: 16, paddingVertical: 12 },
  text: { flex: 1, gap: 2, marginRight: -2 },
  sub: { flexDirection: "row", alignItems: "center", gap: 4 },
  flexShrink: { flexShrink: 1 },
});
