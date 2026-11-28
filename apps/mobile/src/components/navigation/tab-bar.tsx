import { fixed, radii, shell } from "@trace/ui-tokens";
import { useEffect, useState } from "react";
import { type LayoutChangeEvent, Pressable, StyleSheet, View } from "react-native";
import { GestureDetector, usePanGesture } from "react-native-gesture-handler";
import Animated, {
  runOnJS,
  useAnimatedStyle,
  useReducedMotion,
  useSharedValue,
  withSpring,
  withTiming,
} from "react-native-reanimated";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { fontFamily } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { Glass } from "./glass";
import { BADGED_TAB, TABS, type TabItem } from "./tabs";

// Glass capsule with a tinted pill that glides to the active tab on a spring
// and stretches while it travels (original app_shell.dart _TabBar). Tap a
// tab, or press and drag along the bar: the pill follows the finger 1:1 with a
// tick per tab, and the tab changes on release, landing where the throw heads.

// Critically damped: a tap has no momentum, so the pill settles without bouncing.
const SPRING = { mass: 1, stiffness: 420, damping: 41 };
const INNER = shell.barHeight - shell.barPad * 2;

/** Progressive resistance past either end. */
function rubber(over: number) {
  "worklet";
  return 0.35 * (1 - 1 / (over * 1.6 + 1));
}

function TabButton({ tab, selected, badge, onPress }: { tab: TabItem; selected: boolean; badge?: string; onPress: () => void }) {
  const { c } = useTheme();
  const scale = useSharedValue(1);
  const press = useAnimatedStyle(() => ({ transform: [{ scale: scale.value }] }));
  const fg = selected ? c.ink : c.ink2;
  const Icon = tab.icon;
  return (
    <Pressable
      style={styles.tab}
      accessibilityRole="tab"
      accessibilityState={{ selected }}
      accessibilityLabel={badge ? `${tab.label}, ${badge} to review` : tab.label}
      onPressIn={() => (scale.value = withTiming(0.92, { duration: 90 }))}
      onPressOut={() => (scale.value = withTiming(1, { duration: 160 }))}
      onPress={onPress}
    >
      <Animated.View style={[styles.tabInner, press]}>
        <View>
          <Icon size={24} color={fg} strokeWidth={selected ? 2.4 : 1.9} />
          {badge ? (
            <View style={[styles.badge, { backgroundColor: c.expense }]}>
              <Text style={[styles.badgeText, { color: c.onPrimary }]}>{badge}</Text>
            </View>
          ) : null}
        </View>
        {/* Three labels share the bar: they stop growing at 130% text (the label for TalkBack carries the full word). */}
        <Text
          numberOfLines={1}
          adjustsFontSizeToFit
          maxFontSizeMultiplier={1.3}
          style={{ marginTop: 3, fontSize: 11, letterSpacing: 0, color: fg, fontFamily: fontFamily(selected ? 600 : 500, 11, false) }}
        >
          {tab.label}
        </Text>
      </Animated.View>
    </Pressable>
  );
}

export function TabBar({ index, reviewCount, onSelect }: { index: number; reviewCount: number; onSelect: (i: number) => void }) {
  const { c, dark } = useTheme();
  const reduced = useReducedMotion();
  const n = TABS.length;
  const [width, setWidth] = useState(0);
  const tabW = width / n;
  const pos = useSharedValue(index);
  const from = useSharedValue(index);
  const dragging = useSharedValue(0);
  const grab = useSharedValue(0);
  const [preview, setPreview] = useState<number | null>(null);
  const previewSV = useSharedValue(-1);

  // Follow the selected tab (tap, scrub release, or navigation elsewhere).
  useEffect(() => {
    from.value = pos.value;
    pos.value = reduced ? index : withSpring(index, SPRING);
  }, [index, reduced, from, pos]);

  const pill = useAnimatedStyle(() => {
    const p = pos.value;
    const span = Math.abs(index - from.value);
    // 0 at rest, 1 mid-flight: the pill stretches, then settles.
    let travel = span < 0.001 ? 0 : Math.sin(Math.PI * Math.min(1, Math.max(0, Math.abs(p - from.value) / span)));
    let stretch = (18 * travel * Math.min(span, 2)) / 2 + 6 * travel;
    if (dragging.value) {
      // Held: the pill swells slightly, like a lens under the finger.
      travel = 1;
      stretch = 12;
    }
    return { left: p * tabW - stretch / 2, top: travel * 2, bottom: travel * 2, width: tabW + stretch };
  });

  const nearest = (p: number) => {
    "worklet";
    return Math.min(n - 1, Math.max(0, Math.round(p)));
  };

  const scrub = usePanGesture({
    activeOffsetX: [-8, 8],
    failOffsetY: [-14, 14],
    onActivate: (e) => {
      const pillCentre = (pos.value + 0.5) * tabW;
      // Grabbing the pill keeps the offset; grabbing elsewhere centres it.
      grab.value = Math.abs(e.x - pillCentre) <= tabW / 2 ? pillCentre - e.x : 0;
      dragging.value = 1;
      previewSV.value = nearest(pos.value);
      runOnJS(setPreview)(previewSV.value);
      runOnJS(Haptics.select)();
    },
    onUpdate: (e) => {
      const max = n - 1;
      // 1:1 inside the bar; a little resistance past either end.
      let p = (e.x + grab.value) / tabW - 0.5;
      if (p < 0) p = -rubber(-p);
      if (p > max) p = max + rubber(p - max);
      pos.value = p;
      const near = nearest(p);
      if (near !== previewSV.value) {
        previewSV.value = near;
        runOnJS(setPreview)(near);
        runOnJS(Haptics.select)();
      }
    },
    onDeactivate: (e) => {
      // Land where the throw is heading, then hand the finger's velocity to the spring.
      const v = e.velocityX / tabW;
      const target = nearest(pos.value + (v * 0.99) / (1 - 0.99) / 1000);
      dragging.value = 0;
      from.value = pos.value;
      pos.value = withSpring(target, { ...SPRING, velocity: v });
      runOnJS(setPreview)(null);
      runOnJS(onSelect)(target);
    },
  });

  const shown = preview ?? index;
  const badge = reviewCount > 0 ? (reviewCount > 99 ? "99+" : String(reviewCount)) : undefined;

  return (
    <View style={[styles.shadowWrap, !dark && styles.shadow]} accessibilityRole="tablist" accessibilityLabel="Tab bar">
      <Glass radius={radii.pill} style={{ padding: shell.barPad }}>
        <GestureDetector gesture={scrub}>
          <View style={styles.row} onLayout={(e: LayoutChangeEvent) => setWidth(e.nativeEvent.layout.width)}>
            {width > 0 && (
              <Animated.View
                pointerEvents="none"
                style={[styles.pill, { backgroundColor: withAlpha(c.ink, dark ? 0.14 : 0.08) }, pill]}
              />
            )}
            {TABS.map((tab, i) => (
              <TabButton
                key={tab.name}
                tab={tab}
                selected={i === shown}
                badge={tab.name === BADGED_TAB ? badge : undefined}
                onPress={() => onSelect(i)}
              />
            ))}
          </View>
        </GestureDetector>
      </Glass>
    </View>
  );
}

const styles = StyleSheet.create({
  shadowWrap: { borderRadius: radii.pill },
  shadow: { shadowColor: fixed.nearBlack, shadowOpacity: 0.14, shadowRadius: 36, shadowOffset: { width: 0, height: 14 }, elevation: 12 },
  row: { height: INNER, flexDirection: "row" },
  pill: { position: "absolute", borderRadius: radii.pill },
  tab: { flex: 1 },
  tabInner: { flex: 1, alignItems: "center", justifyContent: "center", paddingHorizontal: 4 },
  badge: { position: "absolute", top: -3, right: -10, minWidth: 16, height: 16, borderRadius: 8, paddingHorizontal: 4, alignItems: "center", justifyContent: "center" },
  badgeText: { fontSize: 10, fontFamily: "Inter-SemiBold", lineHeight: 12 },
});
