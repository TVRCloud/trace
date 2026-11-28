import { getSvgPath } from "figma-squircle";
import { type ReactNode, useState } from "react";
import { type LayoutChangeEvent, StyleSheet, View, type ViewProps } from "react-native";
import Svg, { Path } from "react-native-svg";

// Apple-style continuous corners on every platform (design.md, Shape). Android
// has no native continuous corners (React Native's borderCurve is iOS-only),
// so the shape is drawn: Figma's corner smoothing, as SVG, behind the content.
// The web gets the same look from CSS corner-shape: squircle.
//
// Later, with our own native build, this file can switch to a native renderer
// (react-native-fast-squircle) without the screens changing.

/** Corner smoothing close to Apple's continuous corners (Figma's "iOS" preset is 0.6). */
export const SQUIRCLE_SMOOTHING = 0.6;

/** The squircle outline for a box, or "" before it has a size. */
export function squirclePath(width: number, height: number, radius: number, inset = 0): string {
  if (width <= 0 || height <= 0) return "";
  return getSvgPath({
    width: width - inset * 2,
    height: height - inset * 2,
    cornerRadius: Math.min(radius, (Math.min(width, height) - inset * 2) / 2),
    cornerSmoothing: SQUIRCLE_SMOOTHING,
    preserveSmoothing: true,
  });
}

/** Measures a view so its squircle can be drawn at its size. */
export function useLayoutSize() {
  const [size, setSize] = useState({ width: 0, height: 0 });
  const onLayout = (e: LayoutChangeEvent) => {
    const { width, height } = e.nativeEvent.layout;
    setSize((s) => (s.width === width && s.height === height ? s : { width, height }));
  };
  return { size, onLayout };
}

/**
 * A view whose background (and optional border) is a squircle. Use it for
 * rounded surfaces (cards, fields, tiles, messages). Circles and pills keep
 * borderRadius: they're meant to be perfectly round.
 * Note: it draws the background; it doesn't clip children (none need it yet).
 */
export function Squircle({
  radius,
  fill = "transparent",
  stroke,
  strokeWidth = 0,
  style,
  children,
  ...props
}: ViewProps & { radius: number; fill?: string; stroke?: string; strokeWidth?: number; children?: ReactNode }) {
  const { size, onLayout } = useLayoutSize();
  const inset = stroke ? strokeWidth / 2 : 0;
  const d = squirclePath(size.width, size.height, radius, inset);
  return (
    <View {...props} style={style} onLayout={onLayout}>
      {d ? (
        <Svg style={[StyleSheet.absoluteFill, { pointerEvents: "none" }]} width={size.width} height={size.height}>
          <Path d={d} transform={inset ? `translate(${inset} ${inset})` : undefined} fill={fill} stroke={stroke} strokeWidth={stroke ? strokeWidth : 0} />
        </Svg>
      ) : null}
      {children}
    </View>
  );
}
