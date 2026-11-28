import { ListChecks } from "lucide-react-native";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { EmptyState } from "@/components/ui/empty-state";

/** Review (pushed): captured payments waiting for one tap to confirm. Placeholder. */
export function ReviewScreen() {
  return (
    <LargeTitleScreen title="Review" back>
      <EmptyState icon={ListChecks} title="All caught up" body="Anything Trace isn't sure about waits here for one tap to confirm." />
    </LargeTitleScreen>
  );
}
