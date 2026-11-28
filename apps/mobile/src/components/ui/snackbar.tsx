import { radii, shell, space } from "@trace/ui-tokens";
import { useEffect } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import Animated, { FadeInDown, FadeOutDown } from "react-native-reanimated";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";
import { Squircle } from "./squircle";
import { Text } from "./text";

export type SnackbarMessage = { id: number; text: string; action?: { label: string; onPress: () => void } };

/**
 * A short message above the tab bar (original SnackBar), with at most one
 * action such as Undo. Hides itself after 5 seconds; screen readers hear it.
 */
export function Snackbar({ message, onHide }: { message: SnackbarMessage | null; onHide: () => void }) {
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  useEffect(() => {
    if (!message) return;
    const timer = setTimeout(onHide, 5000);
    return () => clearTimeout(timer);
  }, [message, onHide]);
  if (!message) return null;
  return (
    <View style={[styles.layer, { bottom: shell.barClearance + insets.bottom - space.l, pointerEvents: "box-none" }]}>
      <Animated.View key={message.id} entering={FadeInDown.duration(200)} exiting={FadeOutDown.duration(160)}>
        <Squircle radius={radii.md} fill={c.toast} style={styles.bar} accessibilityLiveRegion="polite" accessibilityRole="alert">
          <Text style={[textStyle("bodySm"), styles.text, { color: c.onToast }]}>{message.text}</Text>
          {message.action ? (
            <Pressable
              accessibilityRole="button"
              hitSlop={8}
              onPress={() => {
                message.action?.onPress();
                onHide();
              }}
            >
              <Text style={[textStyle("label"), { color: c.toastAction }]}>{message.action.label}</Text>
            </Pressable>
          ) : null}
        </Squircle>
      </Animated.View>
    </View>
  );
}

const styles = StyleSheet.create({
  layer: { position: "absolute", left: space.gutter, right: space.gutter, alignItems: "center" },
  bar: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 48, paddingHorizontal: space.gutter, paddingVertical: space.m, maxWidth: 480, width: "100%" },
  text: { flex: 1 },
});
