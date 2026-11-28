import { rowColors } from "@trace/ui-tokens";
import { router } from "expo-router";
import { Tags } from "lucide-react-native";
import { ListRow } from "@/components/ui/list-row";

/** Profile's door to Categories. */
export function CategoriesRow() {
  return <ListRow icon={Tags} tint={rowColors.purple} title="Categories" detail="Add, rename, recolour or archive" onPress={() => router.push("/categories")} />;
}
