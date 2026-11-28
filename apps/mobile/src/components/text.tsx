import { Text as RNText, type TextProps } from "react-native";
import { type TypeName, textStyle, useTheme } from "@/theme";

type Tone = "ink" | "ink2" | "ink3" | "link" | "onPrimary" | "expense" | "income";

/** Text from the type scale, in a theme colour. Scales with the system font size. */
export function Text({ variant = "body", tone = "ink", style, ...props }: TextProps & { variant?: TypeName; tone?: Tone }) {
  const { c } = useTheme();
  return <RNText {...props} style={[textStyle(variant), { color: c[tone] }, style]} />;
}
