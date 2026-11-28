import { hero, space } from "@trace/ui-tokens";
import { type ReactNode, useState } from "react";
import { StyleSheet, View } from "react-native";
import { HeroCard } from "@/components/brand/hero-card";
import { ProfileAvatar } from "@/components/brand/profile-avatar";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { Button } from "@/components/ui/button";
import { Text } from "@/components/ui/text";
import { authClient } from "@/lib/auth-client";

/**
 * Profile (pushed from the avatar; the original Settings): who's signed in,
 * rows the route adds (e.g. "Check for updates"), and sign out.
 */
export function ProfileScreen({ rows }: { rows?: ReactNode }) {
  const { data } = authClient.useSession();
  const [signingOut, setSigningOut] = useState(false);
  const name = data?.user.name ?? "";
  return (
    <LargeTitleScreen title="Profile" back showAlerts={false}>
      <HeroCard padding={space.l}>
        <View style={styles.row}>
          <ProfileAvatar name={name} size={56} />
          <View style={styles.fill}>
            <Text variant="title3" style={{ color: hero.ink }}>
              {name}
            </Text>
            <Text variant="bodySm" style={{ color: hero.ink2 }}>
              {data?.user.email}
            </Text>
          </View>
        </View>
      </HeroCard>
      {rows ? <View style={styles.rows}>{rows}</View> : null}
      <View style={styles.signOut}>
        <Button
          variant="secondary"
          label="Sign out"
          loading={signingOut}
          onPress={async () => {
            setSigningOut(true);
            await authClient.signOut();
            setSigningOut(false);
          }}
        />
      </View>
    </LargeTitleScreen>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", gap: space.m },
  fill: { flex: 1 },
  rows: { marginTop: space.l, gap: space.s },
  signOut: { marginTop: space.xl },
});
