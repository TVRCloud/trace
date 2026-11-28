import { fixed, radii, space } from "@trace/ui-tokens";
import { Eye, EyeOff, type LucideIcon } from "lucide-react-native";
import { type ComponentRef, forwardRef, useImperativeHandle, useRef, useState } from "react";
import { Pressable, StyleSheet, TextInput, type TextInputProps, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";
import { withAlpha } from "@/utils/with-alpha";
import { Squircle } from "./squircle";
import { Text } from "./text";

export type TextFieldRef = ComponentRef<typeof TextInput>;

const HEIGHT = 56;

/**
 * Text field (Apple / Stripe style): a short label above, a 56-tall
 * continuous-corner box with a hairline border, and on focus an ember border
 * (expense colour on error), no glow. `glass` is the
 * see-through version for the dark auth screens. Optional leading icon;
 * secure fields get a show/hide button.
 */
export const TextField = forwardRef<
  TextFieldRef,
  TextInputProps & { label: string; icon?: LucideIcon; error?: string; secure?: boolean; hint?: string; glass?: boolean; hideLabel?: boolean }
>(function TextField({ label, icon: Icon, error, secure = false, hint, glass = false, hideLabel = false, style, onFocus, onBlur, ...props }, ref) {
  const { c } = useTheme();
  const input = useRef<TextFieldRef>(null);
  useImperativeHandle(ref, () => input.current!, []);
  const [focused, setFocused] = useState(false);
  const [visible, setVisible] = useState(false);
  const active = focused || !!error;

  const accent = error ? c.expense : c.hero;
  // Focus is a clean ember border (expense on error), no glow ring. Glass is the dark auth ground's field: solid (the dot
  // grid never shows through) with a light hairline.
  const fill = c.card;
  const border = active ? accent : glass ? withAlpha(fixed.white, 0.14) : c.line2;

  return (
    <View style={styles.wrap}>
      {/* hideLabel: placeholder-only look; the label still names the field for screen readers. */}
      {hideLabel ? null : (
        <Text variant="subhead" tone={error ? "expense" : "ink2"} style={styles.label}>
          {label}
        </Text>
      )}
      <View>
        {/* Tapping anywhere on the box (padding, icon) focuses the input. */}
        <Pressable accessible={false} onPress={() => input.current?.focus()}>
        <Squircle radius={radii.md} fill={fill} stroke={border} strokeWidth={active ? 1.5 : 1} style={styles.box}>
          {Icon ? <Icon size={20} color={focused ? c.ink : c.ink3} style={styles.icon} /> : null}
          <TextInput
            ref={input}
            // No Android underline: the box draws the only border. A
            // transparent background replaces Android's EditText drawable,
            // whose focused underline otherwise shows near the bottom edge.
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
  box: { height: HEIGHT, flexDirection: "row", alignItems: "center", paddingLeft: space.gutter },
  icon: { marginRight: space.m },
  // Inset from the box with its own corners, so Android's square autofill
  // highlight (Expo Go; builds turn it off) stays inside the squircle.
  input: { flex: 1, height: HEIGHT - 16, borderRadius: 10, paddingVertical: 0, paddingRight: space.gutter, backgroundColor: "transparent" },
  trailing: { width: 48, height: 48, alignItems: "center", justifyContent: "center" },
  message: { paddingHorizontal: 2 },
});
