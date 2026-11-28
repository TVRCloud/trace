import { Plus } from "lucide-react-native";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { EmptyState } from "@/components/ui/empty-state";

/** New entry (sheet from the round button): expense, income or transfer. Placeholder. */
export function NewEntryScreen() {
  return (
    <LargeTitleScreen title="New entry" back showAlerts={false}>
      <EmptyState icon={Plus} title="Coming next" body="Add an expense, income or transfer in a few taps." />
    </LargeTitleScreen>
  );
}
