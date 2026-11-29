import { fixed, radii } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { StyleSheet, View, type ViewStyle } from "react-native";
import Svg, { Defs, LinearGradient, Path, RadialGradient, Rect, Stop } from "react-native-svg";
import { useTheme } from "@/hooks/use-theme";
import { squirclePath, useLayoutSize } from "./squircle";

/**
 * The raised surface for cards that aren't the hero (old Slab): card colour
 * (a faint light-to-dark gradient in dark mode), a 1px rim, a small shadow
 * in light mode, and an optional soft tint from the top-right corner.
 */
export function Slab({ children, tint, radius = radii.lg, padding = 16, style }: { children: ReactNode; tint?: string; radius?: number; padding?: number; style?: ViewStyle }) {
  const { c, dark } = useTheme();
  const { size, onLayout } = useLayoutSize();
  const { width: w, height: h } = size;
  const outline = squirclePath(w, h, radius);
  const rim = squirclePath(w, h, radius, 0.5);
  return (
    <View onLayout={onLayout} style={[!dark && styles.shadow, { padding }, style]}>
      {outline ? (
        <Svg style={StyleSheet.absoluteFill} width={w} height={h} viewBox={`0 0 ${w} ${h}`} preserveAspectRatio="none">
          <Defs>
            <LinearGradient id="slabBase" x1="0" y1="0" x2="0" y2="1">
              <Stop offset="0" stopColor={dark ? "#26262A" : c.card} />
              <Stop offset="1" stopColor={c.card} />
            </LinearGradient>
            {tint ? (
              <RadialGradient id="slabTint" cx={w} cy={-h * 0.05} r={Math.max(w, h) * 1.1} gradientUnits="userSpaceOnUse">
                <Stop offset="0" stopColor={tint} stopOpacity={dark ? 0.26 : 0.16} />
                <Stop offset="1" stopColor={tint} stopOpacity={0} />
              </RadialGradient>
            ) : null}
            <LinearGradient id="slabRim" x1="0" y1="0" x2="1" y2="1">
              <Stop offset="0" stopColor={dark ? fixed.white : fixed.nearBlack} stopOpacity={dark ? 0.2 : 0.08} />
              <Stop offset="0.5" stopColor={dark ? fixed.white : fixed.nearBlack} stopOpacity={0} />
              <Stop offset="1" stopColor={fixed.white} stopOpacity={dark ? 0.05 : 0} />
            </LinearGradient>
          </Defs>
          <Path d={outline} fill="url(#slabBase)" />
          {tint ? <Path d={outline} fill="url(#slabTint)" /> : null}
          <Path d={rim} fill="none" stroke="url(#slabRim)" strokeWidth={1} />
          <Rect width={0} height={0} />
        </Svg>
      ) : null}
      {children}
    </View>
  );
}

const styles = StyleSheet.create({
  shadow: { shadowColor: "#000000", shadowOpacity: 0.06, shadowRadius: 12, shadowOffset: { width: 0, height: 2 }, elevation: 1 },
});
