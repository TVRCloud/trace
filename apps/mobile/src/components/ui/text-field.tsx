import { fixed, radii, space } from "@trace/ui-tokens";
import { Eye, EyeOff, type LucideIcon } from "lucide-react-native";
import { type ComponentRef, forwardRef, useEffect, useImperativeHandle, useRef, useState } from "react";
import { Pressable, StyleSheet, TextInput, type TextInputProps, View } from "react-native";
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from "react-native-reanimated";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { Squircle } from "./squircle";
import { Text } from "./text";

export type TextFieldRef = ComponentRef<typeof TextInput>;

const HEIGHT = 56;
const RING = 4;

/**
 * Text field (Apple / Stripe style): a short label above, a 56-tall
 * continuous-corner box with a hairline border, and on focus an ember border
 * with a soft ring around it (expense colour on error). `glass` is the
 * see-through version for the dark auth screens. Optional leading icon;
 * secure fields get a show/hide button.
 */
export const TextField = forwardRef<
  TextFieldRef,
  TextInputProps & { label: string; icon?: LucideIcon; error?: string; secure?: boolean; hint?: string; glass?: boolean; hideLabel?: boolean }
>(function TextField({ label, icon: Icon, error, secure = false, hint, glass = false, hideLabel = false, style, onFocus, onBlur, ...props }, ref) {
  const { c } = useTheme();
  const reduced = useReducedMotion();
  const input = useRef<TextFieldRef>(null);
  useImperativeHandle(ref, () => input.current!, []);
  const [focused, setFocused] = useState(false);
  const [visible, setVisible] = useState(false);
  const active = focused || !!error;
  const ring = useSharedValue(0);
  useEffect(() => {
    ring.value = reduced ? (active ? 1 : 0) : withTiming(active ? 1 : 0, { duration: 160 });
  }, [active, ring, reduced]);
  const ringStyle = useAnimatedStyle(() => ({ opacity: ring.value }));

  const accent = error ? c.expense : c.hero;
  // Glass: the dark auth ground's field. A solid fill (the ground's dot grid
  // must not show through) with a light hairline.
  const fill = c.card;
  const border = active ? accent : glass ? withAlpha(fixed.white, 0.12) : c.line2;

  return (
    <View style={styles.wrap}>
      {/* hideLabel: placeholder-only look; the label still names the field for screen readers. */}
      {hideLabel ? null : (
        <Text variant="subhead" tone={error ? "expense" : "ink2"} style={styles.label}>
          {label}
        </Text>
      )}
      <View>
        {/* The focus ring is a stroke outside the box, never a fill behind it
            (a fill would tint see-through fields). */}
        <Animated.View style={[styles.ring, { pointerEvents: "none" }, ringStyle]}>
          <Squircle radius={radii.md + RING} stroke={withAlpha(accent, 0.25)} strokeWidth={RING} style={styles.fill} />
        </Animated.View>
        {/* Tapping anywhere on the box (padding, icon) focuses the input. */}
        <Pressable accessible={false} onPress={() => input.current?.focus()}>
        <Squircle radius={radii.md} fill={fill} stroke={border} strokeWidth={1.5} style={styles.box}>
          {Icon ? <Icon size={20} color={focused ? c.ink : c.ink3} style={styles.icon} /> : null}
          <TextInput
            ref={input}
            // No Android underline: the box draws the only border.
            underlineColorAndroid="transparent"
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
        </Pressable>
      </View>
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
  wrap: { gap: space.s },
  label: { paddingHorizontal: 2 },
  ring: { position: "absolute", top: -RING, left: -RING, right: -RING, bottom: -RING },
  fill: { flex: 1 },
  box: { height: HEIGHT, flexDirection: "row", alignItems: "center", paddingLeft: space.gutter },
  icon: { marginRight: space.m },
  // Inset from the box with its own corners, so Android's square autofill
  // highlight (Expo Go; builds turn it off) stays inside the squircle.
  input: { flex: 1, height: HEIGHT - 16, borderRadius: 10, paddingVertical: 0, paddingRight: space.gutter },
  trailing: { width: 48, height: 48, alignItems: "center", justifyContent: "center" },
  message: { paddingHorizontal: 2 },
});
