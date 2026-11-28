import { Bell } from "lucide-react-native";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { EmptyState } from "@/components/ui/empty-state";

/** Alerts (pushed from the bell). Placeholder. */
export function AlertsScreen() {
  return (
    <LargeTitleScreen title="Alerts" back showAlerts={false}>
      <EmptyState icon={Bell} title="No alerts" body="Budget warnings, bills due and unusual spending show up here." />
    </LargeTitleScreen>
  );
}
