import { type Account, accountOwes, accountSubtitle, cardUsage, ordinalDay } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { router } from "expo-router";
import { Archive, ArrowLeftRight, Banknote, Pencil } from "lucide-react-native";
import { Alert, Pressable, StyleSheet, View } from "react-native";
import { accountHex } from "@/components/brand/account-visuals";
import { GlowBar } from "@/components/ui/glow-bar";
import { Slab } from "@/components/ui/slab";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";

/**
 * The panel under the front wallet card (old WalletDetail): a Slab tinted
 * with the account's colour; the limit used for a card (green, amber from
 * 30%, red from 70%) or the share of your money; the bill day; text buttons.
 */
export function WalletDetail({ account, own, canTransfer, onEdit, onArchive }: { account: Account; own: number; canTransfer: boolean; onEdit: () => void; onArchive: () => void }) {
  const { c } = useTheme();
  const tone = accountHex(account);
  const limit = account.type === "credit_card" ? account.card?.creditLimit : null;
  const usage = limit ? cardUsage(account.balance, limit) : null;
  const share = !accountOwes(account) && own > 0 ? Math.max(0, account.balance / own) : null;
  const action = (label: string, Icon: typeof Pencil, onPress: () => void) => (
    <Pressable key={label} accessibilityRole="button" onPress={onPress} hitSlop={4} style={styles.action}>
      <Icon size={16} color={c.link} />
      <Text style={[textStyle("label", { size: 16 }), { color: c.link }]}>{label}</Text>
    </Pressable>
  );
  return (
    <Slab tint={tone}>
      <Text variant="headline" numberOfLines={2}>
        {account.name}
      </Text>
      <Text variant="footnote" tone="ink3" style={{ marginTop: 2 }}>
        {accountSubtitle(account)}
      </Text>
      {usage && limit ? (
        <>
          <View style={styles.top16}>
            <GlowBar value={usage.ratio} color={usage.level === "high" ? c.expense : usage.level === "mid" ? c.amber : c.income} ticks={[0.3]} />
          </View>
          <View style={styles.split}>
            <Text variant="footnote" tone="ink3">
              {formatMoney(usage.used, { whole: true })} of {formatMoney(limit, { whole: true })} used
            </Text>
            <Text style={[textStyle("footnote"), { color: usage.over ? c.expense : c.ink2, fontFamily: "Inter-SemiBold" }]}>
              {usage.over ? "Over the limit" : `${formatMoney(usage.available, { whole: true })} available`}
            </Text>
          </View>
        </>
      ) : share !== null ? (
        <>
          <View style={styles.top16}>
            <GlowBar value={share} color={tone} />
          </View>
          <Text variant="footnote" tone="ink3" style={styles.top8}>
            {Math.round(share * 100)}% of the money you hold
          </Text>
        </>
      ) : null}
      {account.card?.dueDay ? (
        <Text variant="footnote" tone="ink3" style={{ marginTop: 2 }}>
          Bill due on the {ordinalDay(account.card.dueDay)}
        </Text>
      ) : null}
      <View style={styles.actions}>
        {canTransfer ? action("Transfer", ArrowLeftRight, () => router.push("/new-entry")) : null}
        {account.type === "cash" ? action("Cash details", Banknote, () => Alert.alert("Coming soon", "Cash details arrive with a later update.")) : null}
        {action("Edit", Pencil, onEdit)}
        {action("Archive", Archive, onArchive)}
      </View>
    </Slab>
  );
}

const styles = StyleSheet.create({
  top16: { marginTop: 16 },
  top8: { marginTop: 8 },
  split: { flexDirection: "row", justifyContent: "space-between", flexWrap: "wrap", gap: 8, marginTop: 8 },
  actions: { flexDirection: "row", flexWrap: "wrap", gap: 8, marginTop: 8 },
  action: { flexDirection: "row", alignItems: "center", gap: 6, minHeight: 44, paddingHorizontal: 8 },
});
