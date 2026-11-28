import { hero, space } from "@trace/ui-tokens";
import { useState } from "react";
import { ScrollView, StyleSheet, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { Button } from "@/components/ui/button";
import { HeroCard } from "@/components/brand/hero-card";
import { Text } from "@/components/ui/text";
import { authClient } from "@/lib/auth-client";
import { useTheme } from "@/hooks/use-theme";

// Placeholder until the Phase 1 Overview (port of the original Home tab).
export function HomeScreen() {
  const { c } = useTheme();
  const { data } = authClient.useSession();
  const [signingOut, setSigningOut] = useState(false);
  const firstName = data?.user.name.split(" ")[0] || "there";

  return (
    <SafeAreaView style={[styles.fill, { backgroundColor: c.bg }]} edges={["top", "bottom"]}>
      <ScrollView contentContainerStyle={styles.content}>
        <Text variant="largeTitle" accessibilityRole="header">
          Hi, {firstName}
        </Text>
        <Text variant="body" tone="ink2" style={{ marginTop: space.s }}>
          Signed in as {data?.user.email}
        </Text>
        <HeroCard style={{ marginTop: space.l }} padding={space.l}>
          <Text variant="title3" style={{ color: hero.ink }}>
            Your overview is on its way
          </Text>
          <Text variant="bodySm" style={{ color: hero.ink2, marginTop: space.s }}>
            Accounts, transactions and budgets arrive next. Your account is ready for them.
          </Text>
        </HeroCard>
        <View style={{ marginTop: "auto", paddingTop: space.xl }}>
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
      </ScrollView>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  content: { flexGrow: 1, padding: space.gutter + 8 },
});
