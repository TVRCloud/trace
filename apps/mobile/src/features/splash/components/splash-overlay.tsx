import { space } from "@trace/ui-tokens";
import { useEffect } from "react";
import { StyleSheet, View } from "react-native";
import Animated, {
  Easing,
  interpolate,
  runOnJS,
  useAnimatedStyle,
  useDerivedValue,
  useReducedMotion,
  useSharedValue,
  withTiming,
} from "react-native-reanimated";
import { BrandMark } from "@/components/brand/brand-mark";
import { Text } from "@/components/ui/text";
import { textStyle } from "@/theme/typography";
import { useTheme } from "@/hooks/use-theme";

// Launch splash drawn over the first screen (original splash_overlay.dart).
// It opens on exactly what the native launch screen shows (the mark, centred,
// on the app background, app.json expo-splash-screen), so the hand-off has no
// jump; then the ring turns once, the name fades up, and the whole thing
// lifts away to reveal the app already loaded beneath it. Under "reduce
// motion" it's a short cross-fade.

const seg = (t: number, a: number, b: number) => {
  "worklet";
  return Math.min(1, Math.max(0, (t - a) / (b - a)));
};
const easeInOutCubic = Easing.inOut(Easing.cubic);
const easeOutCubic = Easing.out(Easing.cubic);
const easeInCubic = Easing.in(Easing.cubic);
const easeOut = Easing.out(Easing.quad);

export function SplashOverlay({ onDone }: { onDone: () => void }) {
  const { c } = useTheme();
  const reduced = useReducedMotion();
  const v = useSharedValue(0);

  useEffect(() => {
    v.value = withTiming(1, { duration: reduced ? 250 : 1700, easing: Easing.linear }, (finished) => {
      if (finished) runOnJS(onDone)();
    });
  }, [onDone, reduced, v]);

  const spin = useDerivedValue(() => (reduced ? 0 : easeInOutCubic(seg(v.value, 0.05, 0.6))));
  const overlay = useAnimatedStyle(() => {
    const fade = reduced ? v.value : easeOut(seg(v.value, 0.7, 1));
    return { opacity: 1 - fade };
  });
  const content = useAnimatedStyle(() => {
    const lift = reduced ? 0 : easeInCubic(seg(v.value, 0.68, 1));
    return { transform: [{ scale: 1 + lift * 0.35 }] };
  });
  const name = useAnimatedStyle(() => {
    const n = reduced ? 1 : easeOutCubic(seg(v.value, 0.12, 0.45));
    return { opacity: n, transform: [{ translateY: interpolate(n, [0, 1], [10, 0]) }] };
  });

  return (
    <Animated.View
      style={[StyleSheet.absoluteFill, styles.center, { pointerEvents: "none" }, { backgroundColor: c.bg }, overlay]}
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
    >
      <Animated.View style={[styles.center, content]}>
        <BrandMark size={128} ringTurns={spin} />
        <View style={{ height: space.l }} />
        <Animated.View style={name}>
          <Text style={textStyle("title3", { size: 22, tracking: -0.5 })}>Trace</Text>
        </Animated.View>
      </Animated.View>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  center: { alignItems: "center", justifyContent: "center" },
});
