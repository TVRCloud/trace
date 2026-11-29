import { TabShell } from "@/components/navigation/tab-shell";
import { useCaptureSync } from "@/hooks/use-capture-sync";
import { useSettings } from "@/hooks/use-settings";

export default function TabsLayout() {
  // Loads settings once signed in: every amount shows in the base currency.
  useSettings();
  // Sends bank messages caught while the app was closed (ADR 0025).
  useCaptureSync();
  return <TabShell />;
}
