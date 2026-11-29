import { StyleSheet, View } from "react-native";
import Svg, { Defs, LinearGradient, Rect, Stop } from "react-native-svg";
import { useLayoutSize } from "./squircle";
import { useTheme } from "@/hooks/use-theme";
import { withAlpha } from "@/utils/with-alpha";

/** A progress bar that glows (old GlowBar): 8 tall, track ink 9%, fill fading in from 70%, optional tick marks. */
export function GlowBar({ value, color, ticks = [] }: { value: number; color: string; ticks?: number[] }) {
  const { c } = useTheme();
  const { size, onLayout } = useLayoutSize();
  const w = size.width;
  const fill = w ? Math.max(8, Math.min(1, Math.max(0, value)) * w) : 0;
  return (
    <View onLayout={onLayout} style={styles.wrap} importantForAccessibility="no-hide-descendants">
      <View style={[styles.track, { backgroundColor: withAlpha(c.ink.slice(0, 7), 0.09) }]} />
      {w ? (
        <View style={[styles.fill, { width: fill, shadowColor: color }]}>
          <Svg width={fill} height={8}>
            <Defs>
              <LinearGradient id="glow" x1="0" y1="0" x2="1" y2="0">
                <Stop offset="0" stopColor={color} stopOpacity={0.7} />
                <Stop offset="1" stopColor={color} stopOpacity={1} />
              </LinearGradient>
            </Defs>
            <Rect width={fill} height={8} rx={4} fill="url(#glow)" />
          </Svg>
        </View>
      ) : null}
      {w ? ticks.map((t) => <View key={t} style={[styles.tick, { left: t * w - 0.75, backgroundColor: withAlpha(c.ink.slice(0, 7), 0.28) }]} />) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { height: 8, justifyContent: "center" },
  track: { position: "absolute", top: 0, left: 0, right: 0, bottom: 0, borderRadius: 4 },
  fill: { position: "absolute", left: 0, top: 0, height: 8, borderRadius: 4, shadowOpacity: 0.45, shadowRadius: 10, shadowOffset: { width: 0, height: 2 }, elevation: 2 },
  tick: { position: "absolute", top: -2, bottom: -2, width: 1.5, borderRadius: 1 },
});
