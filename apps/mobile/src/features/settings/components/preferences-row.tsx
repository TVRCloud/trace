import { CURRENCY_NAMES } from "@trace/shared/settings";
import { rowColors } from "@trace/ui-tokens";
import { router } from "expo-router";
import { Globe } from "lucide-react-native";
import { ListRow } from "@/components/ui/list-row";
import { useSettings } from "@/hooks/use-settings";

/** Profile's "Preferences" row: currency, week start and time zone at a glance. */
export function PreferencesRow() {
  const s = useSettings();
  return <ListRow icon={Globe} tint={rowColors.blue} title="Preferences" detail={`${CURRENCY_NAMES[s.baseCurrency]} · ${s.timezone.split("/").at(-1)?.replace(/_/g, " ")}`} onPress={() => router.push("/preferences")} />;
}
