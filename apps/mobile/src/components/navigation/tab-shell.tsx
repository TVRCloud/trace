import { shell, space } from "@trace/ui-tokens";
import { TabList, TabSlot, TabTrigger, Tabs, useTabTrigger } from "expo-router/ui";
import { useEffect, useRef } from "react";
import { BackHandler, Platform, StyleSheet, ToastAndroid, View } from "react-native";
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from "react-native-reanimated";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { useWindowClass } from "@/hooks/use-window-class";
import { Haptics } from "@/lib/haptics";
import { BarVisibilityProvider, useBarShown } from "./bar-visibility";
import { BlurScope } from "./blur-target";
import { NewEntryButton } from "./new-entry-button";
import { SideRail } from "./side-rail";
import { TabBar } from "./tab-bar";
import { TABS } from "./tabs";

// The three-tab shell (original app_shell.dart). Compact windows: the glass
// tab bar with the New entry button beside it, both sliding away together
// while scrolling down. Medium and wide windows: the side rail instead. Back
// on a tab goes to Overview; on Overview, a second press within 2 s exits.

function Chrome({ reviewCount }: { reviewCount: number }) {
  const { hasRail } = useWindowClass();
  const insets = useSafeAreaInsets();
  const reduced = useReducedMotion();
  const { switchTab, getTrigger } = useTabTrigger({ name: TABS[0]!.name });
  const index = Math.max(0, TABS.findIndex((t) => getTrigger(t.name)?.isFocused));
  const shown = useBarShown()!;
  const lastBack = useRef(0);

  function select(i: number) {
    const tab = TABS[i]!;
    if (i !== index) Haptics.select();
    shown.value = 1;
    // Re-tapping the active tab pops it back to its root.
    switchTab(tab.name, { resetOnFocus: i === index });
  }

  useEffect(() => {
    if (Platform.OS !== "android") return;
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      if (index !== 0) {
        switchTab(TABS[0]!.name, {});
        return true;
      }
      const now = Date.now();
      if (now - lastBack.current < 2000) return false;
      lastBack.current = now;
      ToastAndroid.show("Press back again to exit", ToastAndroid.SHORT);
      return true;
    });
    return () => sub.remove();
  }, [index, switchTab]);

  const slide = useAnimatedStyle(() => {
    const v = reduced ? 1 : shown.value;
    return {
      opacity: withTiming(v, { duration: 260 }),
      transform: [{ translateY: withTiming((1 - v) * shell.barHeight * 1.6, { duration: 260 }) }],
    };
  });

  if (hasRail) return <SideRail index={index} reviewCount={reviewCount} onSelect={select} />;

  return (
    <Animated.View
      style={[styles.barWrap, { paddingBottom: Math.max(insets.bottom, 10), pointerEvents: "box-none" }, slide]}
    >
      <View style={styles.barRow}>
        <View style={styles.bar}>
          <TabBar index={index} reviewCount={reviewCount} onSelect={select} />
        </View>
        <NewEntryButton />
      </View>
    </Animated.View>
  );
}

export function TabShell({ reviewCount = 0 }: { reviewCount?: number }) {
  // 1 = bar shown; the tab screens' scroll handlers drive it (bar-visibility.tsx).
  const shown = useSharedValue(1);
  return (
    <BarVisibilityProvider shown={shown}>
      <Tabs style={styles.fill}>
        <TabList style={styles.hidden}>
          {TABS.map((t) => (
            <TabTrigger key={t.name} name={t.name} href={t.href} />
          ))}
        </TabList>
        {/* The tab bar's glass blurs the tab content scrolling under it. */}
        <BlurScope overlay={<Chrome reviewCount={reviewCount} />}>
          <TabSlot style={styles.fill} />
        </BlurScope>
      </Tabs>
    </BarVisibilityProvider>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  hidden: { display: "none" },
  barWrap: { position: "absolute", left: 0, right: 0, bottom: 0, alignItems: "center" },
  barRow: { flexDirection: "row", alignItems: "center", width: "100%", maxWidth: shell.barMaxWidth, paddingHorizontal: space.gutter, gap: space.m },
  bar: { flex: 1 },
});
