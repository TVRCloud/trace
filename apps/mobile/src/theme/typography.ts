import { type TextStyleToken, type } from "@trace/ui-tokens";
import type { TextStyle } from "react-native";

// Type styles from the shared tokens (ADR 0017). Fonts are the original app's
// TTFs, embedded by the expo-font config plugin (app.json); on Android each
// weight is its own family, named after the file.

const interByWeight = { 400: "Inter-Regular", 500: "Inter-Medium", 600: "Inter-SemiBold", 700: "Inter-Bold" } as const;

/** The font family for a weight and size: Bricolage for display sizes (its Display cut from 40), Inter otherwise. */
export function fontFamily(weight: TextStyleToken["weight"], size: number, display: boolean): string {
  if (!display && size < 24) return interByWeight[weight];
  const bold = weight >= 700;
  if (size >= 40) return bold ? "BricolageGrotesqueDisplay-Bold" : "BricolageGrotesqueDisplay-SemiBold";
  if (display || size >= 24) return bold ? "BricolageGrotesque-Bold" : "BricolageGrotesque-SemiBold";
  return interByWeight[weight];
}

export type TypeName = keyof typeof type;

/** A text style from the type scale. Android needs the family per weight, so fontWeight isn't set. */
export function textStyle(name: TypeName, overrides?: { size?: number; tracking?: number; leading?: number }): TextStyle {
  const t = type[name];
  const size = overrides?.size ?? t.size;
  return {
    fontFamily: fontFamily(t.weight, size, t.display),
    fontSize: size,
    letterSpacing: overrides?.tracking ?? t.tracking,
    lineHeight: Math.round(size * (overrides?.leading ?? t.leading)),
  };
}

/** Money: Inter under 24, Bricolage from 24, tabular figures always (moneyStyle). */
export function moneyText(size: number, weight: TextStyleToken["weight"] = 700): TextStyle {
  const display = size >= 24;
  const leading = size >= 40 ? 1.05 : 1.2;
  const tracking = size >= 40 ? -1.2 : size >= 28 ? -0.7 : size >= 20 ? -0.4 : -0.1;
  return {
    fontFamily: fontFamily(weight, size, display),
    fontSize: size,
    letterSpacing: tracking,
    lineHeight: Math.round(size * leading),
    fontVariant: ["tabular-nums"],
  };
}
