import { fixed } from "@trace/ui-tokens";
import { StyleSheet, useWindowDimensions } from "react-native";
import Svg, { Defs, RadialGradient, Rect, Stop } from "react-native-svg";
import { useTheme } from "@/hooks/use-theme";

/** The tour's lamplight, still: a warm ember pool from the top and cool slate from below. */
export function EmberGlow() {
  const { c, dark } = useTheme();
  const { width, height } = useWindowDimensions();
  return (
    <Svg style={[StyleSheet.absoluteFill, { pointerEvents: "none" }]} width={width} height={height}>
      <Defs>
        <RadialGradient id="ember" cx={width * 0.7} cy={-height * 0.05} r={width * 1.1} gradientUnits="userSpaceOnUse">
          <Stop offset="0" stopColor={c.hero} stopOpacity={dark ? 0.22 : 0.18} />
          <Stop offset="1" stopColor={c.hero} stopOpacity={0} />
        </RadialGradient>
        <RadialGradient id="slate" cx={0} cy={height * 1.05} r={width} gradientUnits="userSpaceOnUse">
          <Stop offset="0" stopColor={fixed.glowSlate} stopOpacity={dark ? 0.28 : 0.1} />
          <Stop offset="1" stopColor={fixed.glowSlate} stopOpacity={0} />
        </RadialGradient>
      </Defs>
      <Rect width={width} height={height} fill="url(#ember)" />
      <Rect width={width} height={height} fill="url(#slate)" />
    </Svg>
  );
}
