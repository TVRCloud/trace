import { getSvgPath } from "figma-squircle";
import { type ReactNode, useState } from "react";
import { type LayoutChangeEvent, PixelRatio, StyleSheet, View, type ViewProps } from "react-native";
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

/**
 * Measures a view so its squircle can be drawn at its size. Sizes are
 * snapped to whole device pixels: a fractional size puts an edge between
 * pixels, and its border then renders thinner on that side.
 */
export function useLayoutSize() {
  const [size, setSize] = useState({ width: 0, height: 0 });
  const onLayout = (e: LayoutChangeEvent) => {
    const width = PixelRatio.roundToNearestPixel(e.nativeEvent.layout.width);
    const height = PixelRatio.roundToNearestPixel(e.nativeEvent.layout.height);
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
  // The stroke is centred on the path, so the path sits half a stroke inside
  // the edge, rounded to a pixel so all four sides render the same width.
  const inset = stroke ? PixelRatio.roundToNearestPixel(strokeWidth / 2) : 0;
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
