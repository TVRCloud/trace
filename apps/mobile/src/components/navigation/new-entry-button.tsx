import { shell } from "@trace/ui-tokens";
import { router } from "expo-router";
import { Plus } from "lucide-react-native";
import { Pressable, StyleSheet } from "react-native";
import Animated, { useAnimatedStyle, useSharedValue, withTiming } from "react-native-reanimated";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { withAlpha } from "@/utils/with-alpha";

/**
 * The round primary button beside the tab bar (under the rail on a wide
 * window): a new expense, income or transfer. Presses in on touch-down; the
 * sheet rises from the bottom edge (original NewEntryButton).
 */
export function NewEntryButton() {
  const { c, dark } = useTheme();
  const scale = useSharedValue(1);
  const press = useAnimatedStyle(() => ({ transform: [{ scale: scale.value }] }));
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel="New entry"
      onPressIn={() => (scale.value = withTiming(0.9, { duration: 90 }))}
      onPressOut={() => (scale.value = withTiming(1, { duration: 160 }))}
      onPress={() => {
        Haptics.select();
        router.push("/new-entry");
      }}
    >
      <Animated.View
        style={[
          styles.button,
          { backgroundColor: c.primary },
          // Light: a plain lift. Dark: a faint halo of its own off-white (a black shadow vanishes on the page).
          dark
            ? { shadowColor: c.primary, shadowOpacity: 0.14, shadowRadius: 18, elevation: 0 }
            : { shadowColor: withAlpha(c.ink, 1), shadowOpacity: 0.14, shadowRadius: 18, shadowOffset: { width: 0, height: 12 }, elevation: 10 },
          press,
        ]}
      >
        <Plus size={30} color={c.onPrimary} strokeWidth={2.4} />
      </Animated.View>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  button: { width: shell.newEntrySize, height: shell.newEntrySize, borderRadius: shell.newEntrySize / 2, alignItems: "center", justifyContent: "center" },
});
