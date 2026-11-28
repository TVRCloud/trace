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
  // A border is drawn as two filled shapes, the outer one in the border colour
  // and the inner one (inset by the border width, radius reduced to match) in
  // the fill. Filled shapes render the same width on every side; a stroke
  // centred on the edge renders unevenly on Android. A transparent fill falls
  // back to a stroke (there's nothing to cover the outer shape with).
  const width = stroke ? PixelRatio.roundToNearestPixel(strokeWidth) : 0;
  const layered = !!stroke && width > 0 && fill !== "transparent";
  const outer = squirclePath(size.width, size.height, radius);
  const inner = layered ? squirclePath(size.width, size.height, Math.max(0, radius - width), width) : "";
  const strokeOnly = stroke && !layered ? squirclePath(size.width, size.height, radius, width / 2) : "";
  return (
    <View {...props} style={style} onLayout={onLayout}>
      {outer ? (
        <Svg
          style={[StyleSheet.absoluteFill, { pointerEvents: "none" }]}
          width={size.width}
          height={size.height}
          // Android draws into a bitmap of the view's real pixel size, which
          // can be a pixel shorter or narrower than the layout size; without a
          // viewBox the last row (the bottom border) was cut off. The viewBox
          // stretches the drawing to exactly the pixels the view has. Width and
          // height stay the measured numbers: percentages change layout on
          // Android and broke every squircle-based component.
          viewBox={`0 0 ${size.width} ${size.height}`}
          preserveAspectRatio="none"
        >
          {layered ? (
            <>
              <Path d={outer} fill={stroke} />
              <Path d={inner} transform={`translate(${width} ${width})`} fill={fill} />
            </>
          ) : strokeOnly ? (
            <Path d={strokeOnly} transform={`translate(${width / 2} ${width / 2})`} fill={fill} stroke={stroke} strokeWidth={width} />
          ) : (
            <Path d={outer} fill={fill} />
          )}
        </Svg>
      ) : null}
      {children}
    </View>
  );
}
