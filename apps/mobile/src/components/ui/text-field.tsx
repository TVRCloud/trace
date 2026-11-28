import { fixed, radii, space } from "@trace/ui-tokens";
import { Eye, EyeOff, type LucideIcon } from "lucide-react-native";
import { type ComponentRef, forwardRef, useEffect, useState } from "react";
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
  TextInputProps & { label: string; icon?: LucideIcon; error?: string; secure?: boolean; hint?: string; glass?: boolean }
>(function TextField({ label, icon: Icon, error, secure = false, hint, glass = false, style, onFocus, onBlur, ...props }, ref) {
  const { c } = useTheme();
  const reduced = useReducedMotion();
  const [focused, setFocused] = useState(false);
  const [visible, setVisible] = useState(false);
  const active = focused || !!error;
  const ring = useSharedValue(0);
  useEffect(() => {
    ring.value = reduced ? (active ? 1 : 0) : withTiming(active ? 1 : 0, { duration: 160 });
  }, [active, ring, reduced]);
  const ringStyle = useAnimatedStyle(() => ({ opacity: ring.value }));

  const accent = error ? c.expense : c.hero;
  // Glass: see-through fill and hairline for fields sitting on the dark auth ground.
  const fill = glass ? withAlpha(fixed.white, 0.06) : c.card;
  const border = active ? accent : glass ? withAlpha(fixed.white, 0.12) : c.line2;

  return (
    <View style={styles.wrap}>
      <Text variant="subhead" tone={error ? "expense" : "ink2"} style={styles.label}>
        {label}
      </Text>
      <View>
        <Animated.View style={[styles.ring, { pointerEvents: "none" }, ringStyle]}>
          <Squircle radius={radii.md + RING} fill={withAlpha(accent, 0.16)} style={styles.fill} />
        </Animated.View>
        <Squircle radius={radii.md} fill={fill} stroke={border} strokeWidth={active ? 1.5 : 1} style={styles.box}>
          {Icon ? <Icon size={20} color={focused ? c.ink : c.ink3} style={styles.icon} /> : null}
          <TextInput
            ref={ref}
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
  input: { flex: 1, height: HEIGHT, paddingVertical: 0, paddingRight: space.gutter },
  trailing: { width: 48, height: 48, alignItems: "center", justifyContent: "center" },
  message: { paddingHorizontal: 2 },
});
