import { Target } from "lucide-react-native";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { EmptyState } from "@/components/ui/empty-state";

/** Plan (pushed): budgets, goals, bills and the rest. Placeholder. */
export function PlanScreen() {
  return (
    <LargeTitleScreen title="Plan" back>
      <EmptyState icon={Target} title="Plans come next" body="Budgets, spend limits, goals and bills will live here." />
    </LargeTitleScreen>
  );
}
