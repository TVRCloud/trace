import { fixed, hero, radii } from "@trace/ui-tokens";
import { type ReactNode, useMemo, useState } from "react";
import { type LayoutChangeEvent, StyleSheet, View, type ViewStyle } from "react-native";
import Svg, { Circle, ClipPath, Defs, G, LinearGradient, Path, RadialGradient, Rect, Stop } from "react-native-svg";
import { squirclePath } from "@/components/ui/squircle";
import { useTheme } from "@/hooks/use-theme";
import { SchemeContext } from "@/theme/scheme-context";

// The one bold surface per screen (old HeroCard, shared/premium.dart):
// graphite gradient, ember light low right and slate light high left at 22%,
// a fine grain, a light rim, radius 32, padding 24/24/24/16. Its contents
// always use the dark theme, whatever the phone's setting.

export function HeroCard({ children, style, padding }: { children: ReactNode; style?: ViewStyle; padding?: number }) {
  const { dark } = useTheme();
  const [box, setBox] = useState({ w: 0, h: 0 });
  const onLayout = (e: LayoutChangeEvent) => setBox({ w: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height });
  // Grain: one 1.1px speck per 90px², fixed positions so it doesn't shimmer.
  const specks = useMemo(() => {
    let seed = 11;
    const rand = () => ((seed = (seed * 16807) % 2147483647) - 1) / 2147483646;
    const n = Math.min(600, Math.round((box.w * box.h) / 90));
    return Array.from({ length: n }, () => ({ x: rand(), y: rand() }));
  }, [box.w, box.h]);
  const { w, h } = box;
  const pad = padding === undefined ? styles.pad : { padding };

  return (
    <View onLayout={onLayout} style={[styles.shadow, { shadowOpacity: dark ? 0.55 : 0.28 }, pad, style]}>
      {w > 0 && (
        <Svg style={StyleSheet.absoluteFill} width={w} height={h} viewBox={`0 0 ${w} ${h}`} preserveAspectRatio="none">
          <Defs>
            <ClipPath id="heroShape">
              <Path d={squirclePath(w, h, radii.xl)} />
            </ClipPath>
            <LinearGradient id="heroBase" x1="0" y1="0" x2="1" y2="1">
              <Stop offset="0" stopColor={hero.gradient[0]} />
              <Stop offset="1" stopColor={hero.gradient[1]} />
            </LinearGradient>
            <RadialGradient id="heroEmber" cx={w * 1.075} cy={h * 1.125} r={Math.max(w, h) * 0.5} gradientUnits="userSpaceOnUse">
              <Stop offset="0" stopColor={fixed.glowEmber} stopOpacity={0.22} />
              <Stop offset="1" stopColor={fixed.glowEmber} stopOpacity={0} />
            </RadialGradient>
            <RadialGradient id="heroSlate" cx={-w * 0.05} cy={-h * 0.1} r={Math.max(w, h) * 0.55} gradientUnits="userSpaceOnUse">
              <Stop offset="0" stopColor={fixed.glowSlate} stopOpacity={0.22} />
              <Stop offset="1" stopColor={fixed.glowSlate} stopOpacity={0} />
            </RadialGradient>
            <LinearGradient id="heroRim" x1="0" y1="0" x2="1" y2="1">
              <Stop offset="0" stopColor={fixed.white} stopOpacity={0.2} />
              <Stop offset="0.5" stopColor={fixed.white} stopOpacity={0} />
              <Stop offset="1" stopColor={fixed.white} stopOpacity={0.05} />
            </LinearGradient>
          </Defs>
          <G clipPath="url(#heroShape)">
            <Rect width={w} height={h} fill="url(#heroBase)" />
            <Rect width={w} height={h} fill="url(#heroEmber)" />
            <Rect width={w} height={h} fill="url(#heroSlate)" />
            {specks.map((s, i) => (
              <Circle key={i} cx={s.x * w} cy={s.y * h} r={0.55} fill={fixed.white} fillOpacity={0.06} />
            ))}
          </G>
          <Path d={squirclePath(w, h, radii.xl, 0.5)} fill="none" stroke="url(#heroRim)" strokeWidth={1} />
        </Svg>
      )}
      <SchemeContext.Provider value="dark">{children}</SchemeContext.Provider>
    </View>
  );
}

const styles = StyleSheet.create({
  pad: { paddingLeft: 24, paddingTop: 24, paddingRight: 24, paddingBottom: 16 },
  shadow: { shadowColor: fixed.nearBlack, shadowRadius: 24, shadowOffset: { width: 0, height: 12 }, elevation: 8 },
});
