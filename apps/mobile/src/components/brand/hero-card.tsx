import { fixed, hero, radii, space } from "@trace/ui-tokens";
import { type ReactNode, useMemo, useState } from "react";
import { type LayoutChangeEvent, StyleSheet, View, type ViewStyle } from "react-native";
import Svg, { Circle, ClipPath, Defs, G, LinearGradient, Path, RadialGradient, Rect, Stop } from "react-native-svg";
import { squirclePath } from "@/components/ui/squircle";

// The one bold surface per screen (original HeroCard, lib/shared/premium.dart):
// graphite in both themes, a fine grain, warm ember light low in one corner
// and cool slate light high in the other. Its contents use the hero ink.
// The whole drawing is clipped to a squircle (continuous corners, design.md).

export function HeroCard({ children, style, padding = space.gutter }: { children: ReactNode; style?: ViewStyle; padding?: number }) {
  const [box, setBox] = useState({ w: 0, h: 0 });
  const onLayout = (e: LayoutChangeEvent) => setBox({ w: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height });
  // Grain: specks of light, fixed positions so it doesn't shimmer between renders.
  const specks = useMemo(() => {
    let seed = 7;
    const rand = () => ((seed = (seed * 16807) % 2147483647) - 1) / 2147483646;
    return Array.from({ length: 160 }, () => ({ x: rand(), y: rand(), r: 0.4 + rand() * 0.5 }));
  }, []);

  return (
    <View onLayout={onLayout} style={[styles.card, { padding }, style]}>
      {box.w > 0 && (
        <Svg style={StyleSheet.absoluteFill} width={box.w} height={box.h} viewBox={`0 0 ${box.w} ${box.h}`} preserveAspectRatio="none">
          <Defs>
            <ClipPath id="shape">
              <Path d={squirclePath(box.w, box.h, radii.lg)} />
            </ClipPath>
            <LinearGradient id="base" x1="0" y1="0" x2="0.4" y2="1">
              <Stop offset="0" stopColor={hero.gradient[0]} />
              <Stop offset="1" stopColor={hero.gradient[1]} />
            </LinearGradient>
            <RadialGradient id="ember" cx={box.w} cy={box.h * 1.05} r={Math.max(box.w, box.h) * 0.75} gradientUnits="userSpaceOnUse">
              <Stop offset="0" stopColor={fixed.glowEmber} stopOpacity={0.42} />
              <Stop offset="1" stopColor={fixed.glowEmber} stopOpacity={0} />
            </RadialGradient>
            <RadialGradient id="slate" cx={-box.w * 0.05} cy={-box.h * 0.1} r={Math.max(box.w, box.h) * 0.6} gradientUnits="userSpaceOnUse">
              <Stop offset="0" stopColor={fixed.glowSlate} stopOpacity={0.4} />
              <Stop offset="1" stopColor={fixed.glowSlate} stopOpacity={0} />
            </RadialGradient>
          </Defs>
          <G clipPath="url(#shape)">
          <Rect width={box.w} height={box.h} fill="url(#base)" />
          <Rect width={box.w} height={box.h} fill="url(#ember)" />
          <Rect width={box.w} height={box.h} fill="url(#slate)" />
          {specks.map((s, i) => (
            <Circle key={i} cx={s.x * box.w} cy={s.y * box.h} r={s.r} fill={fixed.white} fillOpacity={0.06} />
          ))}
          </G>
        </Svg>
      )}
      {children}
    </View>
  );
}

const styles = StyleSheet.create({
  card: {},
});
