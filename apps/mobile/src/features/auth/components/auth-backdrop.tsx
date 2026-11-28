import { fixed, hero } from "@trace/ui-tokens";
import { StyleSheet, View } from "react-native";
import { useLayoutSize } from "@/components/ui/squircle";
import Svg, { Circle, Defs, LinearGradient, Pattern, RadialGradient, Rect, Stop } from "react-native-svg";

/** Spacing of the dot grid, in points. */
const GRID = 10;

/**
 * The auth screens' ground (direction C): graphite in both themes with warm
 * ember light high on the right, cool slate light low on the left, and an
 * even grid of faint dots over it (mock-up C). A regular grid, not random
 * grain.
 */
export function AuthBackdrop() {
  // Measured, not the window size: on Android edge-to-edge the window can be
  // shorter than the screen (it leaves out the navigation bar), which left a
  // band at the bottom without the background.
  const { size, onLayout } = useLayoutSize();
  const { width: w, height: h } = size;
  return (
    <View style={[StyleSheet.absoluteFill, { pointerEvents: "none" }]} onLayout={onLayout}>
      {w > 0 ? (
    <Svg style={StyleSheet.absoluteFill} width={w} height={h} viewBox={`0 0 ${w} ${h}`} preserveAspectRatio="none">
      <Defs>
        <LinearGradient id="base" x1="0" y1="0" x2="0.3" y2="1">
          <Stop offset="0" stopColor={hero.gradient[0]} />
          <Stop offset="1" stopColor={fixed.nearBlack} />
        </LinearGradient>
        <RadialGradient id="ember" cx={w * 1.05} cy={h * 0.08} r={w * 0.95} gradientUnits="userSpaceOnUse">
          <Stop offset="0" stopColor={fixed.glowEmber} stopOpacity={0.5} />
          <Stop offset="1" stopColor={fixed.glowEmber} stopOpacity={0} />
        </RadialGradient>
        <RadialGradient id="slate" cx={-w * 0.15} cy={h * 0.62} r={w * 0.9} gradientUnits="userSpaceOnUse">
          <Stop offset="0" stopColor={fixed.glowSlate} stopOpacity={0.35} />
          <Stop offset="1" stopColor={fixed.glowSlate} stopOpacity={0} />
        </RadialGradient>
        <Pattern id="dots" width={GRID} height={GRID} patternUnits="userSpaceOnUse">
          <Circle cx={GRID / 2} cy={GRID / 2} r={0.8} fill={fixed.white} fillOpacity={0.07} />
        </Pattern>
      </Defs>
      <Rect width={w} height={h} fill="url(#base)" />
      <Rect width={w} height={h} fill="url(#ember)" />
      <Rect width={w} height={h} fill="url(#slate)" />
      <Rect width={w} height={h} fill="url(#dots)" />
    </Svg>
      ) : null}
    </View>
  );
}
