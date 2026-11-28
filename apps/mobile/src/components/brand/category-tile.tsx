import { fixed, rowColors } from "@trace/ui-tokens";
import { Car, Clapperboard, type LucideIcon, ShoppingBag, ShoppingBasket, Tag, UtensilsCrossed } from "lucide-react-native";
import { View } from "react-native";

// Category style (original core/category_style.dart): one solid fill per
// category with a white glyph. Same colour a category has everywhere.
const styles: Record<string, { icon: LucideIcon; color: string }> = {
  food: { icon: UtensilsCrossed, color: rowColors.amber },
  groceries: { icon: ShoppingBasket, color: rowColors.green },
  shopping: { icon: ShoppingBag, color: rowColors.purple },
  transport: { icon: Car, color: rowColors.blue },
  entertainment: { icon: Clapperboard, color: rowColors.pink },
};

export function categoryStyle(category: string) {
  return styles[category] ?? { icon: Tag, color: rowColors.graphite };
}

export function CategoryTile({ category, size = 44 }: { category: string; size?: number }) {
  const { icon: Icon, color } = categoryStyle(category);
  return (
    <View
      style={{ width: size, height: size, borderRadius: size * 0.35, backgroundColor: color, alignItems: "center", justifyContent: "center" }}
    >
      <Icon size={size * 0.5} color={fixed.white} strokeWidth={2.2} />
    </View>
  );
}
