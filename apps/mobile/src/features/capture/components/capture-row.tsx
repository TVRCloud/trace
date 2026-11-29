import { rowColors } from "@trace/ui-tokens";
import { router } from "expo-router";
import { MessageSquareText } from "lucide-react-native";
import { ListRow } from "@/components/ui/list-row";

/** Profile's door to Bank messages (capture setup). */
export function CaptureRow() {
  return <ListRow icon={MessageSquareText} tint={rowColors.green} title="Bank messages" detail="Read payments from bank SMS and apps" onPress={() => router.push("/capture")} />;
}
