import { radii, space } from "@trace/ui-tokens";
import { CircleCheck } from "lucide-react-native";
import { useEffect, useState } from "react";
import { StyleSheet } from "react-native";
import Animated, { FadeInUp, FadeOutUp } from "react-native-reanimated";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";

/** "Updated to version x.y.z": shown once after an update, for 4 seconds, then gone for good. */
export function UpdatedNote({ version }: { version: string }) {
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  const [visible, setVisible] = useState(true);
  useEffect(() => {
    const timer = setTimeout(() => setVisible(false), 4000);
    return () => clearTimeout(timer);
  }, []);
  if (!visible) return null;
  return (
    <Animated.View entering={FadeInUp} exiting={FadeOutUp} style={[styles.wrap, { top: insets.top + space.s, pointerEvents: "none" }]}>
      <Squircle radius={radii.md} fill={c.toast} style={styles.toast} accessibilityRole="alert" accessibilityLiveRegion="polite">
        <CircleCheck size={18} color={c.income} />
        <Text variant="subhead" style={{ color: c.onToast }}>
          Updated to version {version}
        </Text>
      </Squircle>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  wrap: { position: "absolute", left: space.gutter, right: space.gutter, alignItems: "center" },
  toast: { flexDirection: "row", alignItems: "center", gap: space.s, paddingHorizontal: space.gutter, paddingVertical: space.m },
});
