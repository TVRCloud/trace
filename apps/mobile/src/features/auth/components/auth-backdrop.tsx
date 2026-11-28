import { fixed, hero } from "@trace/ui-tokens";
import { useMemo } from "react";
import { StyleSheet, useWindowDimensions } from "react-native";
import Svg, { Circle, Defs, LinearGradient, RadialGradient, Rect, Stop } from "react-native-svg";

/**
 * The auth screens' ground (direction C): graphite in both themes with warm
 * ember light high on the right, cool slate light low on the left, and the
 * hero card's fine grain, so it reads as one premium surface.
 */
export function AuthBackdrop() {
  const { width: w, height: h } = useWindowDimensions();
  const specks = useMemo(() => {
    let seed = 11;
    const rand = () => ((seed = (seed * 16807) % 2147483647) - 1) / 2147483646;
    return Array.from({ length: 220 }, () => ({ x: rand(), y: rand(), r: 0.4 + rand() * 0.5 }));
  }, []);
  return (
    <Svg style={[StyleSheet.absoluteFill, { pointerEvents: "none" }]} width={w} height={h}>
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
      </Defs>
      <Rect width={w} height={h} fill="url(#base)" />
      <Rect width={w} height={h} fill="url(#ember)" />
      <Rect width={w} height={h} fill="url(#slate)" />
      {specks.map((s, i) => (
        <Circle key={i} cx={s.x * w} cy={s.y * h} r={s.r} fill={fixed.white} fillOpacity={0.06} />
      ))}
    </Svg>
  );
}
