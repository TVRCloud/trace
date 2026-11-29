import type { Account } from "@trace/shared/accounts";
import { space } from "@trace/ui-tokens";
import { useState } from "react";
import { type LayoutChangeEvent, Pressable, StyleSheet, View } from "react-native";
import Animated, { type SharedValue, useAnimatedScrollHandler, useAnimatedStyle, useSharedValue } from "react-native-reanimated";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { withAlpha } from "@/utils/with-alpha";
import { AccountCard } from "@/components/brand/account-card";

const PEEK = 0.82;

/**
 * The Wallet (old WalletPager): drawn cards side by side, swiped one at a
 * time; the cards beside the front one shrink and dim. Page dots below.
 * Tap a card to edit it, long press to archive.
 */
export function WalletPager({
  accounts,
  index,
  onIndex,
  onEdit,
  onArchive,
}: {
  accounts: Account[];
  index: number;
  onIndex: (index: number) => void;
  onEdit: (account: Account) => void;
  onArchive: (account: Account) => void;
}) {
  const { c } = useTheme();
  const [width, setWidth] = useState(0);
  const scrollX = useSharedValue(0);
  // Old pager: pages are 82% of the width; the card is 12 narrower, left-aligned.
  const interval = width * PEEK;
  const cardWidth = interval - 12;
  const onScroll = useAnimatedScrollHandler((e) => {
    scrollX.value = e.contentOffset.x;
  });
  const onLayout = (e: LayoutChangeEvent) => setWidth(e.nativeEvent.layout.width);

  return (
    <View onLayout={onLayout} style={styles.wrap}>
      {width > 0 ? (
        <Animated.ScrollView
          horizontal
          decelerationRate="fast"
          snapToInterval={interval}
          disableIntervalMomentum
          showsHorizontalScrollIndicator={false}
          onScroll={onScroll}
          scrollEventThrottle={16}
          onMomentumScrollEnd={(e) => {
            const next = Math.round(e.nativeEvent.contentOffset.x / interval);
            if (next !== index) {
              Haptics.select();
              onIndex(Math.max(0, Math.min(accounts.length - 1, next)));
            }
          }}
          contentContainerStyle={{ paddingRight: width - interval }}
        >
          {accounts.map((account, i) => (
            <View key={account.id} style={{ width: interval }}>
            <WalletCard
              account={account}
              position={i}
              interval={interval}
              width={cardWidth}
              scrollX={scrollX}
              onPress={() => onEdit(account)}
              onLongPress={() => onArchive(account)}
            />
            </View>
          ))}
        </Animated.ScrollView>
      ) : null}
      {accounts.length > 1 ? (
        <View style={styles.dots} importantForAccessibility="no-hide-descendants">
          {accounts.map((a, i) => (
            <View key={a.id} style={[styles.dot, i === index ? styles.dotActive : null, { backgroundColor: i === index ? c.ink : withAlpha(c.ink.slice(0, 7), 0.22) }]} />
          ))}
        </View>
      ) : null}
    </View>
  );
}

function WalletCard({
  account,
  position,
  interval,
  width,
  scrollX,
  onPress,
  onLongPress,
}: {
  account: Account;
  position: number;
  interval: number;
  width: number;
  scrollX: SharedValue<number>;
  onPress: () => void;
  onLongPress: () => void;
}) {
  const style = useAnimatedStyle(() => {
    const d = Math.min(1, Math.abs(scrollX.value / interval - position));
    // Anchored at the left edge, like the old pager.
    return { transform: [{ translateX: (-width * 0.1 * d) / 2 }, { scale: 1 - 0.1 * d }], opacity: 1 - 0.45 * d };
  });
  return (
    <Animated.View style={[{ width }, style]}>
      <Pressable
        accessibilityRole="button"
        accessibilityHint="Edits the account. Long press to archive."
        onPress={onPress}
        onLongPress={onLongPress}
      >
        <AccountCard account={account} />
      </Pressable>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  wrap: { gap: space.s },
  dots: { flexDirection: "row", justifyContent: "center", alignItems: "center", gap: 6, paddingVertical: 8 },
  dot: { width: 6, height: 6, borderRadius: 3 },
  dotActive: { width: 18 },
});
