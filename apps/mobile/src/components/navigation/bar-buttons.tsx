import { radii, sizes } from "@trace/ui-tokens";
import { router } from "expo-router";
import { Bell, ChevronLeft, type LucideIcon } from "lucide-react-native";
import { Pressable, StyleSheet, View } from "react-native";
import { ProfileAvatar } from "@/components/brand/profile-avatar";
import { useTheme } from "@/hooks/use-theme";
import { authClient } from "@/lib/auth-client";
import { Haptics } from "@/lib/haptics";
import { Glass } from "./glass";

// The buttons of a page's top bar (original RoundIconButton, AlertsBell,
// ProfileButton): round glass, 44 tap target, icon 20.

export function RoundIconButton({ icon: Icon, label, onPress, dot }: { icon: LucideIcon; label: string; onPress: () => void; dot?: boolean }) {
  const { c } = useTheme();
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={label} onPress={onPress} hitSlop={4}>
      <Glass radius={radii.pill} blur={16} style={styles.round}>
        <View style={styles.center}>
          <Icon size={20} color={c.ink} strokeWidth={2.1} />
          {dot ? <View style={[styles.dot, { backgroundColor: c.expense }]} /> : null}
        </View>
      </Glass>
    </Pressable>
  );
}

/** Back to the previous page (pushed pages). */
export function BackButton() {
  return <RoundIconButton icon={ChevronLeft} label="Back" onPress={() => router.back()} />;
}

/** Alerts: opens the alerts page; a dot while any alert is unread (counts arrive with notifications). */
export function AlertsBell({ unread = 0 }: { unread?: number }) {
  return (
    <RoundIconButton
      icon={Bell}
      label={unread > 0 ? `Alerts, ${unread} unread` : "Alerts"}
      dot={unread > 0}
      onPress={() => {
        Haptics.select();
        router.push("/alerts");
      }}
    />
  );
}

/** The person's avatar at the right end of every tab's top bar; opens Profile. */
export function ProfileButton() {
  const { data } = authClient.useSession();
  return (
    <Pressable accessibilityRole="button" accessibilityLabel="Profile" onPress={() => router.push("/profile")} hitSlop={4}>
      <ProfileAvatar name={data?.user.name ?? ""} size={sizes.tapTarget} />
    </Pressable>
  );
}

const styles = StyleSheet.create({
  round: { width: sizes.tapTarget, height: sizes.tapTarget },
  center: { flex: 1, alignItems: "center", justifyContent: "center" },
  dot: { position: "absolute", top: 10, right: 11, width: 8, height: 8, borderRadius: 4 },
});
