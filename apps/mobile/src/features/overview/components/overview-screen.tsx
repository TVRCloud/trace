import { hero, rowColors, space } from "@trace/ui-tokens";
import { router } from "expo-router";
import { ChartPie, ListChecks, Target } from "lucide-react-native";
import type { ReactNode } from "react";
import { View } from "react-native";
import { HeroCard } from "@/components/brand/hero-card";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { EmptyState } from "@/components/ui/empty-state";
import { ListRow } from "@/components/ui/list-row";
import { Text } from "@/components/ui/text";
import { authClient } from "@/lib/auth-client";

/**
 * Overview tab (placeholder until the Phase 1 dashboard): the hero card and
 * what's coming. `banner` is a slot the route fills (e.g. "Update available").
 */
export function OverviewScreen({ banner }: { banner?: ReactNode }) {
  const { data } = authClient.useSession();
  const firstName = data?.user.name.split(" ")[0] || "there";
  return (
    <LargeTitleScreen title="Overview" showProfile>
      {banner ? <View style={{ marginBottom: space.m }}>{banner}</View> : null}
      <HeroCard padding={space.l}>
        <Text variant="footnote" style={{ color: hero.ink2 }}>
          Hi, {firstName}
        </Text>
        <Text variant="title2" style={{ color: hero.ink, marginTop: space.xs }}>
          Your money, at a glance
        </Text>
        <Text variant="bodySm" style={{ color: hero.ink2, marginTop: space.s }}>
          Spending this week, balances and what needs a look will live here.
        </Text>
      </HeroCard>
      {/* Doors into Review and Plan, which are pushed over the tabs (as in the original Overview). */}
      <View style={{ gap: space.s, marginTop: space.m }}>
        <ListRow icon={ListChecks} tint={rowColors.amber} title="Review" detail="Confirm what Trace captured" onPress={() => router.push("/review")} />
        <ListRow icon={Target} tint={rowColors.indigo} title="Plan" detail="Budgets, goals and bills" onPress={() => router.push("/plan")} />
      </View>
      <EmptyState
        icon={ChartPie}
        title="Nothing to show yet"
        body="Add an account and your first transactions, and your overview fills in."
      />
    </LargeTitleScreen>
  );
}
