import { radii, sizes } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { ActivityIndicator, Pressable, type PressableProps, StyleSheet, View } from "react-native";
import Animated, { useAnimatedStyle, useSharedValue, withTiming } from "react-native-reanimated";
import { textStyle } from "@/theme/typography";
import { useTheme } from "@/hooks/use-theme";
import { Squircle } from "./squircle";
import { Text } from "./text";

// Buttons from the original theme: 56 tall, continuous-corner (squircle) rectangle, primary monochrome
// (off-white in dark, black in light); `text` is the link-coloured text button.
// Responds on touch-down (scale), like the original Pressable.

type Variant = "primary" | "secondary" | "text";

export function Button({
  label,
  variant = "primary",
  loading = false,
  disabled,
  icon,
  ...props
}: Omit<PressableProps, "children"> & { label: string; variant?: Variant; loading?: boolean; icon?: ReactNode }) {
  const { c } = useTheme();
  const scale = useSharedValue(1);
  const pressStyle = useAnimatedStyle(() => ({ transform: [{ scale: scale.value }] }));
  const inactive = disabled || loading;
  const bg = variant === "primary" ? c.primary : variant === "secondary" ? c.card2 : "transparent";
  const fg = variant === "primary" ? c.onPrimary : variant === "secondary" ? c.ink : c.link;

  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled: !!inactive, busy: loading }}
      disabled={inactive}
      onPressIn={() => (scale.value = withTiming(0.97, { duration: 90 }))}
      onPressOut={() => (scale.value = withTiming(1, { duration: 160 }))}
      hitSlop={variant === "text" ? 8 : undefined}
      {...props}
    >
      <Animated.View style={[{ opacity: disabled && !loading ? 0.5 : 1 }, pressStyle]}>
        <Squircle radius={radii.md} fill={bg} style={variant === "text" ? styles.text : styles.filled}>
          {loading ? (
            <ActivityIndicator color={fg} />
          ) : (
            <View style={styles.row}>
              <Text style={[textStyle("label", { size: 16 }), { color: fg }]}>{label}</Text>
              {icon}
            </View>
          )}
        </Squircle>
      </Animated.View>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  filled: { height: sizes.button, alignItems: "center", justifyContent: "center", paddingHorizontal: 24 },
  text: { minHeight: sizes.tapTarget, alignItems: "center", justifyContent: "center", paddingHorizontal: 12 },
  row: { flexDirection: "row", alignItems: "center", gap: 8 },
});
