import { radii, shell } from "@trace/ui-tokens";
import { useEffect } from "react";
import { Pressable, ScrollView, StyleSheet, View } from "react-native";
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from "react-native-reanimated";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { fontFamily } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { Glass } from "./glass";
import { NewEntryButton } from "./new-entry-button";
import { BADGED_TAB, TABS } from "./tabs";

/**
 * The tabs on wide windows (600 and up): a glass column floating at the left
 * edge, vertically centred, with the same tabs, the Review badge and a tinted
 * pill that slides to the active one; the New entry button sits under it.
 * Tap only. Scrolls on its own when the window is shorter than the column.
 */
export function SideRail({ index, reviewCount, onSelect }: { index: number; reviewCount: number; onSelect: (i: number) => void }) {
  const { c, dark } = useTheme();
  const reduced = useReducedMotion();
  const pad = 6;
  const y = useSharedValue(index * shell.railTab);
  useEffect(() => {
    y.value = reduced ? index * shell.railTab : withTiming(index * shell.railTab, { duration: 260 });
  }, [index, reduced, y]);
  const pill = useAnimatedStyle(() => ({ transform: [{ translateY: y.value }] }));

  return (
    <View style={[styles.wrap, { pointerEvents: "box-none" }]}>
      <ScrollView contentContainerStyle={styles.scroll} showsVerticalScrollIndicator={false}>
        <Glass radius={radii.xl} style={{ width: shell.railWidth, padding: pad }}>
          <View accessibilityRole="tablist" accessibilityLabel="Tab bar">
            <Animated.View
              style={[styles.pill, { pointerEvents: "none" }, { backgroundColor: withAlpha(c.ink, dark ? 0.14 : 0.08) }, pill]}
            />
            {TABS.map((tab, i) => {
              const selected = i === index;
              const fg = selected ? c.ink : c.ink2;
              const Icon = tab.icon;
              const badge = tab.name === BADGED_TAB && reviewCount > 0 ? String(Math.min(reviewCount, 99)) : undefined;
              return (
                <Pressable
                  key={tab.name}
                  style={styles.tab}
                  accessibilityRole="tab"
                  accessibilityState={{ selected }}
                  accessibilityLabel={badge ? `${tab.label}, ${badge} to review` : tab.label}
                  onPress={() => onSelect(i)}
                >
                  <View>
                    <Icon size={24} color={fg} strokeWidth={selected ? 2.4 : 1.9} />
                    {badge ? <View style={[styles.dot, { backgroundColor: c.expense }]} /> : null}
                  </View>
                  <Text
                    numberOfLines={1}
                    adjustsFontSizeToFit
                    maxFontSizeMultiplier={1.3}
                    style={{ marginTop: 3, fontSize: 11, color: fg, fontFamily: fontFamily(selected ? 600 : 500, 11, false) }}
                  >
                    {tab.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>
        </Glass>
        <View style={styles.button}>
          <NewEntryButton />
        </View>
      </ScrollView>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { position: "absolute", left: shell.railInset, top: 0, bottom: 0, justifyContent: "center" },
  scroll: { flexGrow: 1, justifyContent: "center", alignItems: "center", paddingVertical: shell.railInset },
  pill: { position: "absolute", left: 0, right: 0, height: shell.railTab, borderRadius: radii.lg },
  tab: { height: shell.railTab, alignItems: "center", justifyContent: "center", paddingHorizontal: 4 },
  dot: { position: "absolute", top: -2, right: -4, width: 8, height: 8, borderRadius: 4 },
  button: { marginTop: 12 },
});
