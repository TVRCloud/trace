import { TabShell } from "@/components/navigation/tab-shell";
import { useSettings } from "@/hooks/use-settings";

export default function TabsLayout() {
  // Loads settings once signed in: every amount shows in the base currency.
  useSettings();
  return <TabShell />;
}
