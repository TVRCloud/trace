import { type Account, accountOwes, accountSubtitle, ordinalDay } from "@trace/shared/accounts";
import { radii, space } from "@trace/ui-tokens";
import { router } from "expo-router";
import { Alert, StyleSheet, View } from "react-native";
import { Button } from "@/components/ui/button";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { withAlpha } from "@/utils/with-alpha";
import { accountHex } from "@/components/brand/account-visuals";
import { CardUsageBar } from "./card-usage-bar";

const comingSoon = (what: string) => Alert.alert("Coming soon", `${what} arrives with a later update.`);

/**
 * The panel under the front wallet card (old WalletDetail): a slab tinted
 * with the account's colour; for a card, how much of the limit is used,
 * otherwise its share of the money you hold; the bill day; and actions.
 */
export function WalletDetail({
  account,
  own,
  canTransfer,
  onEdit,
  onArchive,
}: {
  account: Account;
  own: number;
  canTransfer: boolean;
  onEdit: () => void;
  onArchive: () => void;
}) {
  const { c } = useTheme();
  const limit = account.type === "credit_card" ? account.card?.creditLimit : null;
  const share = !accountOwes(account) && own > 0 ? Math.round((account.balance / own) * 100) : null;
  return (
    <Squircle radius={radii.lg} fill={withAlpha(accountHex(account), 0.12)} style={styles.slab}>
      <View>
        <Text variant="headline" numberOfLines={1}>
          {account.name}
        </Text>
        <Text variant="footnote" tone="ink2">
          {accountSubtitle(account)}
        </Text>
      </View>
      {limit ? (
        <CardUsageBar balance={account.balance} limit={limit} />
      ) : share !== null ? (
        <View style={styles.shareWrap}>
          <View style={[styles.track, { backgroundColor: c.card2 }]}>
            <View style={[styles.fill, { width: `${Math.max(0, Math.min(100, share))}%`, backgroundColor: accountHex(account) }]} />
          </View>
          <Text variant="footnote" tone="ink2">
            {share}% of the money you hold
          </Text>
        </View>
      ) : null}
      {account.card?.dueDay ? (
        <Text variant="footnote" tone="ink2">
          Bill due on the {ordinalDay(account.card.dueDay)}
        </Text>
      ) : null}
      <View style={styles.actions}>
        {canTransfer ? <Button variant="secondary" label="Transfer" onPress={() => router.push("/new-entry")} style={styles.action} /> : null}
        {account.type === "cash" ? <Button variant="secondary" label="Cash details" onPress={() => comingSoon("Cash details")} style={styles.action} /> : null}
        <Button variant="secondary" label="Edit" onPress={onEdit} style={styles.action} />
        <Button variant="secondary" label="Archive" onPress={onArchive} style={styles.action} />
      </View>
    </Squircle>
  );
}

const styles = StyleSheet.create({
  slab: { padding: space.gutter, gap: space.m },
  shareWrap: { gap: space.s },
  track: { height: 8, borderRadius: 4, overflow: "hidden" },
  fill: { height: "100%", borderRadius: 4 },
  actions: { flexDirection: "row", flexWrap: "wrap", gap: space.s },
  action: { flexGrow: 1, flexBasis: "40%" },
});
