import { radii, space } from "@trace/ui-tokens";
import { Eye, EyeOff, type LucideIcon } from "lucide-react-native";
import { type ComponentRef, forwardRef, useEffect, useState } from "react";
import { Pressable, StyleSheet, TextInput, type TextInputProps, View } from "react-native";
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from "react-native-reanimated";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";
import { Squircle } from "./squircle";
import { Text } from "./text";

export type TextFieldRef = ComponentRef<typeof TextInput>;

/**
 * Filled text field with a floating label and a leading icon (the original
 * app's input theme): `card` fill, 22 radius, ember border on focus, expense
 * border and message on error. Secure fields get a show/hide button.
 */
export const TextField = forwardRef<
  TextFieldRef,
  TextInputProps & { label: string; icon?: LucideIcon; error?: string; secure?: boolean; hint?: string }
>(function TextField({ label, icon: Icon, error, secure = false, hint, value, style, onFocus, onBlur, ...props }, ref) {
  const { c } = useTheme();
  const reduced = useReducedMotion();
  const [focused, setFocused] = useState(false);
  const [visible, setVisible] = useState(false);
  const floated = focused || !!value;
  const lift = useSharedValue(floated ? 1 : 0);
  useEffect(() => {
    lift.value = reduced ? (floated ? 1 : 0) : withTiming(floated ? 1 : 0, { duration: 160 });
  }, [floated, lift, reduced]);

  // Resting: the label sits where the text goes. Floated: small, above the text.
  const labelStyle = useAnimatedStyle(() => ({
    transform: [{ translateY: -10 * lift.value }, { scale: 1 - 0.24 * lift.value }],
  }));

  const border = error ? c.expense : focused ? c.hero : "transparent";

  return (
    <View style={styles.wrap}>
      <Squircle radius={radii.row} fill={c.card} stroke={border} strokeWidth={1.4} style={styles.box}>
        {Icon ? <Icon size={20} color={focused ? c.ink : c.ink2} style={styles.icon} /> : null}
        <View style={styles.field}>
          <Animated.View style={[styles.label, { pointerEvents: "none" }, labelStyle]}>
            <Text style={[textStyle("body"), { color: c.ink2 }]} numberOfLines={1}>
              {label}
            </Text>
          </Animated.View>
          <TextInput
            ref={ref}
            value={value}
            accessibilityLabel={label}
            accessibilityHint={error ?? hint}
            placeholderTextColor={c.ink3}
            selectionColor={c.hero}
            cursorColor={c.hero}
            secureTextEntry={secure && !visible}
            onFocus={(e) => {
              setFocused(true);
              onFocus?.(e);
            }}
            onBlur={(e) => {
              setFocused(false);
              onBlur?.(e);
            }}
            style={[styles.input, textStyle("body"), { color: c.ink }, style]}
            {...props}
          />
        </View>
        {secure ? (
          <Pressable
            onPress={() => setVisible((v) => !v)}
            accessibilityRole="button"
            accessibilityLabel={visible ? "Hide password" : "Show password, it will be visible on screen"}
            hitSlop={8}
            style={styles.trailing}
          >
            {visible ? <EyeOff size={20} color={c.ink2} /> : <Eye size={20} color={c.ink2} />}
          </Pressable>
        ) : null}
      </Squircle>
      {error ? (
        <Text variant="footnote" tone="expense" accessibilityLiveRegion="polite" style={styles.message}>
          {error}
        </Text>
      ) : hint ? (
        <Text variant="footnote" tone="ink3" style={styles.message}>
          {hint}
        </Text>
      ) : null}
    </View>
  );
});

const styles = StyleSheet.create({
  wrap: { gap: space.xs },
  box: { minHeight: 60, flexDirection: "row", alignItems: "center", paddingLeft: space.gutter },
  icon: { marginRight: space.m },
  field: { flex: 1, justifyContent: "center", minHeight: 60 },
  label: { position: "absolute", left: 0, right: 0, transformOrigin: "left center" },
  input: { paddingTop: 22, paddingBottom: 8, paddingRight: space.gutter },
  trailing: { width: 48, height: 48, alignItems: "center", justifyContent: "center" },
  message: { paddingHorizontal: space.gutter },
});
