import { useState } from "react";
import { type LayoutChangeEvent, View } from "react-native";
import Svg, { Circle, Defs, LinearGradient, Path, Stop } from "react-native-svg";

/** The trend line (old sparkline): smooth curve, stroke 2, a soft area under it, an end dot with a halo. */
export function Sparkline({ values, color, height = 56 }: { values: readonly number[]; color: string; height?: number }) {
  const [width, setWidth] = useState(0);
  const onLayout = (e: LayoutChangeEvent) => setWidth(e.nativeEvent.layout.width);
  const w = width - 6;
  const h = height - 6;
  const min = Math.min(...values);
  const span = Math.max(...values) - min || 1;
  const pts = values.map((v, i) => ({ x: values.length > 1 ? (i / (values.length - 1)) * w : 0, y: 3 + (h - 3) * (1 - (v - min) / span) }));
  let d = "";
  pts.forEach((p, i) => {
    if (i === 0) d = `M${p.x},${p.y}`;
    else {
      const prev = pts[i - 1]!;
      const mx = (prev.x + p.x) / 2;
      d += ` C${mx},${prev.y} ${mx},${p.y} ${p.x},${p.y}`;
    }
  });
  const last = pts.at(-1);
  return (
    <View onLayout={onLayout} style={{ height }} importantForAccessibility="no-hide-descendants">
      {width > 0 && pts.length > 1 && last ? (
        <Svg width={width} height={height}>
          <Defs>
            <LinearGradient id="sparkArea" x1="0" y1="0" x2="0" y2="1">
              <Stop offset="0" stopColor={color} stopOpacity={0.24} />
              <Stop offset="1" stopColor={color} stopOpacity={0} />
            </LinearGradient>
          </Defs>
          <Path d={`${d} L${last.x},${h} L0,${h} Z`} fill="url(#sparkArea)" />
          <Path d={d} fill="none" stroke={color} strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" />
          <Circle cx={last.x} cy={last.y} r={6} fill={color} fillOpacity={0.25} />
          <Circle cx={last.x} cy={last.y} r={3} fill={color} />
        </Svg>
      ) : null}
    </View>
  );
}
