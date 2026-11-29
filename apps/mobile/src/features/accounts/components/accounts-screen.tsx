import { type Account, accountOwes, netWorthOf } from "@trace/shared/accounts";
import { radii, rowColors, space } from "@trace/ui-tokens";
import { ArrowDown, ArrowUp, HandCoins, Plus, Wallet } from "lucide-react-native";
import { useState } from "react";
import { Alert, Pressable, StyleSheet, View } from "react-native";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { RoundIconButton } from "@/components/navigation/bar-buttons";
import { Button } from "@/components/ui/button";
import { EmptyState } from "@/components/ui/empty-state";
import { InlineMessage } from "@/components/ui/inline-message";
import { ListRow } from "@/components/ui/list-row";
import { Snackbar } from "@/components/ui/snackbar";
import { GroupedSection as Section } from "@/components/ui/grouped-section";
import { Skeleton } from "@/components/ui/skeleton";
import { Slab } from "@/components/ui/slab";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { useWindowClass } from "@/hooks/use-window-class";
import { useAccountsScreen } from "../hooks/use-accounts-screen";
import { AccountRow } from "./account-row";
import { AccountsHero } from "./accounts-hero";
import { ArchivedGroup } from "./archived-group";
import { GroupedSection } from "./grouped-section";
import { WalletDetail } from "./wallet-detail";
import { WalletPager } from "./wallet-pager";

/**
 * Accounts tab (old AccountsScreen): net worth hero, what you own, what you
 * owe, lent and borrowed, the wallet of drawn cards with the front card's
 * details, and archived accounts. Wide windows put the hero and wallet on
 * the left, the lists on the right. Pull to refresh.
 */
export function AccountsScreen() {
  const s = useAccountsScreen();
  const { c } = useTheme();
  const { windowClass } = useWindowClass();
  const [walletIndex, setWalletIndex] = useState(0);
  const [ordering, setOrdering] = useState(false);
  const live = s.all.filter((a) => a.archivedAt === null);
  const archived = s.all.filter((a) => a.archivedAt !== null);
  const own = live.filter((a) => !accountOwes(a));
  const owe = live.filter((a) => accountOwes(a));
  const worth = netWorthOf(s.all);
  const front = live[Math.min(walletIndex, live.length - 1)];
  const wide = windowClass === "expanded";

  const row = (account: Account) => (
    <View key={account.id} style={styles.rowWrap}>
      <View style={styles.flex}>
        <AccountRow account={account} onPress={() => s.open(account)} onLongPress={ordering ? undefined : () => s.archive(account)} />
      </View>
      {ordering ? <MoveButtons onUp={() => s.move(account, -1)} onDown={() => s.move(account, 1)} name={account.name} /> : null}
    </View>
  );

  const lists = (
    <View>
      <GroupedSection title="What you own" addLabel="Add an account" onAdd={() => s.add("bank")}>
        {own.map(row)}
      </GroupedSection>
      <GroupedSection title="What you owe" addLabel="Add a card or loan" onAdd={() => s.add("credit_card")}>
        {owe.map(row)}
      </GroupedSection>
      {live.length > 1 ? (
        <Pressable accessibilityRole="button" onPress={() => setOrdering((v) => !v)} style={styles.orderToggle} hitSlop={8}>
          <Text variant="subhead" tone="link">
            {ordering ? "Done" : "Change order"}
          </Text>
        </Pressable>
      ) : null}
      <View style={styles.top24}>
        <Section>
          <ListRow icon={HandCoins} tint={rowColors.indigo} title="Lent and borrowed" detail="Money you lent or borrowed · coming soon" onPress={() => Alert.alert("Coming soon", "Lent and borrowed arrives with a later update.")} />
        </Section>
      </View>
    </View>
  );

  const wallet = front ? (
    <View>
      <Text variant="subhead" tone="ink2" accessibilityRole="header" style={styles.heading}>
        Wallet
      </Text>
      <WalletPager accounts={live} index={walletIndex} onIndex={setWalletIndex} onEdit={s.open} onArchive={s.archive} />
      <View style={styles.top8} />
      <WalletDetail
        account={front}
        own={worth.own}
        canTransfer={live.length > 1}
        onEdit={() => s.open(front)}
        onArchive={() => s.archive(front)}
      />
    </View>
  ) : null;

  return (
    <View style={styles.flex}>
      <LargeTitleScreen
        title="Accounts"
        showProfile
        actions={<RoundIconButton icon={Plus} label="Add account" onPress={() => s.add()} />}
        onRefresh={() => void s.query.refetch()}
        refreshing={s.query.isRefetching}
      >
        {s.query.isPending ? (
          <Loading />
        ) : s.query.isError ? (
          <View style={styles.stack}>
            <InlineMessage warn message="Your accounts didn't load. Check your connection and try again." />
            <Button variant="secondary" label="Try again" onPress={() => void s.query.refetch()} />
          </View>
        ) : live.length === 0 ? (
          <View style={styles.stack}>
            <Slab tint={c.hero}>
              <EmptyState
                icon={Wallet}
                title="Your wallet is empty"
                body="No accounts yet. Add a bank account, cash or a card to see where your money is."
                action={<Button label="Add account" onPress={() => s.add()} />}
              />
            </Slab>
            <ArchivedGroup accounts={archived} onOpen={s.open} startOpen />
          </View>
        ) : wide ? (
          <View style={styles.columns}>
            <View style={styles.left}>
              <AccountsHero worth={worth} />
              {wallet}
            </View>
            <View style={[styles.flex, styles.stack]}>
              {lists}
              <ArchivedGroup accounts={archived} onOpen={s.open} />
            </View>
          </View>
        ) : (
          <View>
            <AccountsHero worth={worth} />
            {lists}
            {wallet}
            <View style={styles.top24}>
              <ArchivedGroup accounts={archived} onOpen={s.open} />
            </View>
          </View>
        )}
      </LargeTitleScreen>
      <Snackbar message={s.snack} onHide={s.hideSnack} />
    </View>
  );
}

function MoveButtons({ onUp, onDown, name }: { onUp: () => void; onDown: () => void; name: string }) {
  const { c } = useTheme();
  return (
    <View style={styles.move}>
      <Pressable accessibilityRole="button" accessibilityLabel={`Move ${name} up`} onPress={onUp} style={styles.moveButton} hitSlop={4}>
        <ArrowUp size={18} color={c.ink2} />
      </Pressable>
      <Pressable accessibilityRole="button" accessibilityLabel={`Move ${name} down`} onPress={onDown} style={styles.moveButton} hitSlop={4}>
        <ArrowDown size={18} color={c.ink2} />
      </Pressable>
    </View>
  );
}

/** Skeleton blocks shaped like the hero, a list and the wallet (old _Loading). */
function Loading() {
  return (
    <View accessibilityLabel="Loading accounts" accessibilityState={{ busy: true }}>
      <Skeleton height={280} radius={radii.xl} />
      <Skeleton height={180} radius={radii.lg} style={{ marginTop: 32 }} />
      <Skeleton height={120} radius={radii.lg} style={{ marginTop: 24 }} />
    </View>
  );
}

const styles = StyleSheet.create({
  flex: { flex: 1 },
  stack: { gap: space.l },
  columns: { flexDirection: "row", gap: space.l, alignItems: "flex-start" },
  left: { width: 400, gap: space.l },
  heading: { paddingLeft: 16, paddingRight: 16, paddingTop: 24, paddingBottom: 8 },
  top24: { marginTop: 24 },
  top8: { marginTop: 8 },
  rowWrap: { flexDirection: "row", alignItems: "center" },
  orderToggle: { alignSelf: "flex-end", minHeight: 44, justifyContent: "center", paddingHorizontal: 4 },
  move: { flexDirection: "row", paddingRight: space.s },
  moveButton: { width: 40, height: 44, alignItems: "center", justifyContent: "center" },
});
