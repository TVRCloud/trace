import { fixed } from "@trace/ui-tokens";
import { BlurView } from "expo-blur";
import type { ReactNode } from "react";
import { Platform, StyleSheet, View, type ViewStyle } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { withAlpha } from "@/utils/with-alpha";

// Glass material for the tab bar, side rail and bar buttons only (original
// liquid_glass.dart): backdrop blur, a translucent card-coloured body and a
// thin light rim. Content is never drawn on glass.

export function Glass({ children, radius, style, blur = 24 }: { children: ReactNode; radius: number; style?: ViewStyle; blur?: number }) {
  const { c, dark } = useTheme();
  return (
    <View style={[{ borderRadius: radius, overflow: "hidden" }, style]}>
      <BlurView
        intensity={Math.min(100, blur * 3)}
        tint={dark ? "dark" : "light"}
        // Android draws a real blur only with this method; elsewhere it's the default.
        experimentalBlurMethod={Platform.OS === "android" ? "dimezisBlurView" : undefined}
        style={StyleSheet.absoluteFill}
      />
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
