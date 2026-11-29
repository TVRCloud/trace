import { space } from "@trace/ui-tokens";
import { LogOut } from "lucide-react-native";
import { type ReactNode, useState } from "react";
import { StyleSheet, View } from "react-native";
import { HeroCard } from "@/components/brand/hero-card";
import { ProfileAvatar } from "@/components/brand/profile-avatar";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { GroupedSection } from "@/components/ui/grouped-section";
import { ListRow } from "@/components/ui/list-row";
import { Text } from "@/components/ui/text";
import { authClient } from "@/lib/auth-client";
import { textStyle } from "@/theme/typography";
import { useTheme } from "@/hooks/use-theme";

/**
 * Profile (old Settings): the hero with the avatar (68), name and email,
 * then groups of rows the route adds, and Sign out as its own destructive group.
 */
export function ProfileScreen({ rows }: { rows?: ReactNode }) {
  const { data } = authClient.useSession();
  const [signingOut, setSigningOut] = useState(false);
  const name = data?.user.name ?? "";
  return (
    <LargeTitleScreen title="Profile" back showAlerts={false}>
      <View style={styles.top}>
        <HeroCard>
          <Header name={name} email={data?.user.email ?? ""} />
        </HeroCard>
      </View>
      {rows ? <GroupedSection title="Settings">{rows}</GroupedSection> : null}
      <View style={styles.signOut}>
        <GroupedSection>
          <ListRow
            icon={LogOut}
            title={signingOut ? "Signing out…" : "Sign out"}
            destructive
            onPress={async () => {
              if (signingOut) return;
              setSigningOut(true);
              await authClient.signOut();
              setSigningOut(false);
            }}
          />
        </GroupedSection>
      </View>
    </LargeTitleScreen>
  );
}

function Header({ name, email }: { name: string; email: string }) {
  const { c } = useTheme();
  return (
    <View style={styles.row}>
      <ProfileAvatar name={name} size={68} />
      <View style={styles.fill}>
        <Text style={[textStyle("title2"), { color: c.ink }]} numberOfLines={2}>
          {name}
        </Text>
        <Text variant="bodySm" tone="ink2" numberOfLines={1} style={{ marginTop: 2 }}>
          {email}
        </Text>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  top: { marginTop: space.s },
  row: { flexDirection: "row", alignItems: "center", gap: space.gutter, paddingBottom: space.s },
  fill: { flex: 1 },
  signOut: { marginTop: space.l },
});
