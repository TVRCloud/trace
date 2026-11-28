import { fixed } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { StyleSheet, View, type ViewStyle } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { withAlpha } from "@/utils/with-alpha";
import { Backdrop } from "./blur-target";

// Glass material for the tab bar, side rail and bar buttons only (original
// liquid_glass.dart): backdrop blur, a translucent card-coloured body and a
// thin light rim. Content is never drawn on glass.

export function Glass({ children, radius, style, blur = 24 }: { children: ReactNode; radius: number; style?: ViewStyle; blur?: number }) {
  const { c, dark } = useTheme();
  return (
    <View style={[{ borderRadius: radius, overflow: "hidden" }, style]}>
      <Backdrop intensity={Math.min(100, blur * 3)} dark={dark} />
      <View style={[StyleSheet.absoluteFill, { backgroundColor: withAlpha(c.card, dark ? 0.5 : 0.62) }]} />
      <View
        style={[
          StyleSheet.absoluteFill,
          { pointerEvents: "none" },
          { borderRadius: radius, borderWidth: StyleSheet.hairlineWidth * 2, borderColor: withAlpha(fixed.white, dark ? 0.1 : 0.6) },
        ]}
      />
      {children}
    </View>
  );
}
