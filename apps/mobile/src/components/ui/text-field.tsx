import { radii, space } from "@trace/ui-tokens";
import { Eye, EyeOff } from "lucide-react-native";
import { type ComponentRef, forwardRef, useState } from "react";
import { Pressable, StyleSheet, TextInput, type TextInputProps, View } from "react-native";
import { textStyle } from "@/theme/typography";
import { useTheme } from "@/hooks/use-theme";
import { Text } from "./text";

/** Labelled text field: filled card2, error under it (icon-free text, read by TalkBack). */
export type TextFieldRef = ComponentRef<typeof TextInput>;

export const TextField = forwardRef<TextFieldRef, TextInputProps & { label: string; error?: string; secure?: boolean }>(
  function TextField({ label, error, secure = false, style, ...props }, ref) {
    const { c } = useTheme();
    const [focused, setFocused] = useState(false);
    const [visible, setVisible] = useState(false);
    const border = error ? c.expense : focused ? c.link : "transparent";
    return (
      <View style={styles.wrap}>
        <Text variant="caption" tone="ink2" nativeID={`${label}-label`}>
          {label}
        </Text>
        <View style={[styles.box, { backgroundColor: c.card2, borderColor: border }]}>
          <TextInput
            ref={ref}
            accessibilityLabel={label}
            accessibilityLabelledBy={`${label}-label`}
            placeholderTextColor={c.ink3}
            selectionColor={c.link}
            cursorColor={c.link}
            secureTextEntry={secure && !visible}
            onFocus={(e) => {
              setFocused(true);
              props.onFocus?.(e);
            }}
            onBlur={(e) => {
              setFocused(false);
              props.onBlur?.(e);
            }}
            style={[styles.input, textStyle("body"), { color: c.ink }, style]}
            {...props}
          />
          {secure && (
            <Pressable
              onPress={() => setVisible((v) => !v)}
              accessibilityRole="button"
              accessibilityLabel={visible ? "Hide password" : "Show password"}
              hitSlop={8}
              style={styles.eye}
            >
              {visible ? <EyeOff size={20} color={c.ink2} /> : <Eye size={20} color={c.ink2} />}
            </Pressable>
          )}
        </View>
        {error ? (
          <Text variant="footnote" tone="expense" accessibilityLiveRegion="polite">
            {error}
          </Text>
        ) : null}
      </View>
    );
  },
);

const styles = StyleSheet.create({
  wrap: { gap: space.s },
  box: { minHeight: 56, borderRadius: radii.md, borderWidth: 1.5, flexDirection: "row", alignItems: "center" },
  input: { flex: 1, paddingHorizontal: space.gutter, paddingVertical: 14 },
  eye: { width: 48, height: 48, alignItems: "center", justifyContent: "center" },
});
