import { useState } from "react";
import { type LayoutChangeEvent, View } from "react-native";
import Svg, { Polyline } from "react-native-svg";

/** A thin trend line filling its box (decorative; the figure and words carry the meaning). */
export function Sparkline({ values, color, height = 56 }: { values: readonly number[]; color: string; height?: number }) {
  const [width, setWidth] = useState(0);
  const onLayout = (e: LayoutChangeEvent) => setWidth(e.nativeEvent.layout.width);
  const min = Math.min(...values);
  const span = Math.max(...values) - min || 1;
  const points =
    values.length > 1 ? values.map((v, i) => `${(i / (values.length - 1)) * width},${height - 2 - ((v - min) / span) * (height - 4)}`).join(" ") : "";
  return (
    <View onLayout={onLayout} style={{ height }} importantForAccessibility="no-hide-descendants">
      {width > 0 && points ? (
        <Svg width={width} height={height} viewBox={`0 0 ${width} ${height}`} preserveAspectRatio="none">
          <Polyline points={points} fill="none" stroke={color} strokeWidth={1.8} strokeLinejoin="round" strokeLinecap="round" />
        </Svg>
      ) : null}
    </View>
  );
}
