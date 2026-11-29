import { ACCOUNT_TYPE_LABELS, type Account } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { cardFaces, fixed, radii, space } from "@trace/ui-tokens";
import { Nfc } from "lucide-react-native";
import { StyleSheet, View, type ViewStyle } from "react-native";
import Svg, { Circle, ClipPath, Defs, G, LinearGradient, Path, Rect, Stop } from "react-native-svg";
import { Text } from "@/components/ui/text";
import { squirclePath, useLayoutSize } from "@/components/ui/squircle";
import { moneyText, textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { ACCOUNT_ICONS, faceColors, isPlastic } from "./account-visuals";

type Face = Pick<Account, "name" | "type" | "color" | "balance" | "card" | "matchDigits">;

const NETWORK_MARK = { visa: "VISA", mastercard: "mastercard", amex: "AMEX", rupay: "RuPay", discover: "DISCOVER", diners: "Diners" } as const;

/**
 * The drawn account card (old AccountCard): metal or jewel-tone gradient with
 * a soft sheen and two faint rings, chip and contactless on plastic, the type
 * icon otherwise; name and balance at the foot. Fills the width it's given,
 * at a bank card's proportions.
 */
export function AccountCard({ account, style }: { account: Face; style?: ViewStyle }) {
  const { size, onLayout } = useLayoutSize();
  const [from, to] = faceColors(account);
  const plastic = isPlastic(account.type);
  const last = account.card?.lastFour ?? (plastic ? account.matchDigits[0] : undefined);
  const title = account.type === "credit_card" && account.card?.nameOnCard ? account.card.nameOnCard : account.name || "New account";
  const Icon = ACCOUNT_ICONS[account.type];
  const { width: w, height: h } = size;
  const label = `${ACCOUNT_TYPE_LABELS[account.type]} ${account.name}${last ? ` ending ${last}` : ""}, ${formatMoney(account.balance)}`;

  return (
    <View accessible accessibilityRole="image" accessibilityLabel={label} onLayout={onLayout} style={[styles.card, style]}>
      {w > 0 ? (
        <Svg style={StyleSheet.absoluteFill} width={w} height={h} viewBox={`0 0 ${w} ${h}`} preserveAspectRatio="none">
          <Defs>
            <ClipPath id="face">
              <Path d={squirclePath(w, h, radii.lg)} />
            </ClipPath>
            <LinearGradient id="base" x1="0" y1="0" x2="1" y2="1">
              <Stop offset="0" stopColor={from} />
              <Stop offset="1" stopColor={to} />
            </LinearGradient>
            <LinearGradient id="sheen" x1="0" y1="0" x2="1" y2="1">
              <Stop offset="0" stopColor={fixed.white} stopOpacity={0.16} />
              <Stop offset="0.55" stopColor={fixed.white} stopOpacity={0} />
              <Stop offset="1" stopColor={fixed.white} stopOpacity={0.05} />
            </LinearGradient>
          </Defs>
          <G clipPath="url(#face)">
            <Rect width={w} height={h} fill="url(#base)" />
            <Rect width={w} height={h} fill="url(#sheen)" />
            <Circle cx={w * 0.92} cy={h * 0.1} r={h * 0.55} fill="none" stroke={fixed.white} strokeOpacity={0.12} />
            <Circle cx={w * 0.92} cy={h * 0.1} r={h * 0.85} fill="none" stroke={fixed.white} strokeOpacity={0.07} />
          </G>
        </Svg>
      ) : null}
      <View style={styles.top} importantForAccessibility="no-hide-descendants">
        {plastic ? (
          <>
            <Svg width={30} height={22} viewBox="0 0 30 22">
              <Defs>
                <LinearGradient id="chip" x1="0" y1="0" x2="1" y2="1">
                  <Stop offset="0" stopColor={cardFaces.chip[0]} />
                  <Stop offset="1" stopColor={cardFaces.chip[1]} />
                </LinearGradient>
              </Defs>
              <Rect width={30} height={22} rx={5} fill="url(#chip)" />
            </Svg>
            <Nfc size={20} color={withAlpha(fixed.white, 0.85)} />
          </>
        ) : (
          <Icon size={22} color={withAlpha(fixed.white, 0.92)} />
        )}
        <View style={styles.spacer} />
        {last ? <Text style={[moneyText(12, 600), { color: withAlpha(fixed.white, 0.85) }]}>•••• {last}</Text> : null}
      </View>
      <View style={styles.foot} importantForAccessibility="no-hide-descendants">
        <Text numberOfLines={1} style={[textStyle("footnote"), { color: withAlpha(fixed.white, 0.78) }]}>
          {title}
        </Text>
        <View style={styles.row}>
          <Text numberOfLines={1} adjustsFontSizeToFit style={[moneyText(22), styles.balance, { color: fixed.white }]}>
            {formatMoney(account.balance)}
          </Text>
          {account.type === "credit_card" && account.card?.network ? (
            <Text style={[textStyle("caption"), { color: withAlpha(fixed.white, 0.85) }]}>{NETWORK_MARK[account.card.network]}</Text>
          ) : null}
        </View>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  card: { width: "100%", aspectRatio: 188 / 120, padding: space.gutter, justifyContent: "space-between" },
  top: { flexDirection: "row", alignItems: "center", gap: space.s },
  spacer: { flex: 1 },
  foot: { gap: 2 },
  row: { flexDirection: "row", alignItems: "flex-end", gap: space.s },
  balance: { flex: 1 },
});
