import { rowColors } from "@trace/ui-tokens";
import { Download } from "lucide-react-native";
import { GroupedSection } from "@/components/ui/grouped-section";
import { ListRow } from "@/components/ui/list-row";
import { useAppUpdate } from "../hooks/use-app-update";

/** "Update available" on Overview while a newer build is on offer; opens the update sheet. */
export function UpdateBanner() {
  const { offer, openSheet } = useAppUpdate();
  if (!offer) return null;
  return (
    <GroupedSection>
      <ListRow icon={Download} tint={rowColors.green} title="Update available" detail={`Trace ${offer.version} is ready to install`} onPress={openSheet} />
    </GroupedSection>
  );
}
