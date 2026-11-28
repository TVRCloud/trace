import { rowColors } from "@trace/ui-tokens";
import { RefreshCw } from "lucide-react-native";
import { ListRow } from "@/components/ui/list-row";
import { currentVersion } from "../api/app-update";
import { useAppUpdate } from "../hooks/use-app-update";

const DETAIL: Record<string, string> = {
  checking: "Checking…",
  "up-to-date": "You're up to date",
  offline: "Couldn't check. Tap to try again",
};

/** Profile's "Check for updates": shows the result and opens the sheet when there's an update. Hidden outside our own builds. */
export function CheckUpdatesRow() {
  const { supported, latest, phase, checkNow, openSheet } = useAppUpdate();
  if (!supported) return null;
  const ready = phase.kind === "ready" && latest;
  const detail = ready ? `Trace ${latest.version} is ready` : (DETAIL[phase.kind] ?? `Version ${currentVersion()}`);
  return <ListRow icon={RefreshCw} tint={rowColors.indigo} title="Check for updates" detail={detail} onPress={ready ? openSheet : checkNow} />;
}
