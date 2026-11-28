import type { Category, CategoryIcon } from "@trace/shared/categories";
import { fixed, rowColors } from "@trace/ui-tokens";
import {
  ArrowDownLeft,
  ArrowLeftRight,
  Baby,
  BriefcaseBusiness,
  Car,
  Clapperboard,
  Coffee,
  Dumbbell,
  Fuel,
  Gift,
  GraduationCap,
  HeartPulse,
  House,
  type LucideIcon,
  PawPrint,
  Plane,
  Receipt,
  Repeat,
  Shirt,
  ShoppingBag,
  ShoppingBasket,
  Smartphone,
  Tag,
  UtensilsCrossed,
  Zap,
} from "lucide-react-native";
import { View } from "react-native";

/** Lucide icon for each category icon key (same keys as the web). */
export const CATEGORY_ICON_COMPONENTS: Record<CategoryIcon, LucideIcon> = {
  utensils: UtensilsCrossed,
  basket: ShoppingBasket,
  bag: ShoppingBag,
  car: Car,
  fuel: Fuel,
  plane: Plane,
  film: Clapperboard,
  repeat: Repeat,
  receipt: Receipt,
  zap: Zap,
  home: House,
  heart: HeartPulse,
  school: GraduationCap,
  gift: Gift,
  shirt: Shirt,
  phone: Smartphone,
  paw: PawPrint,
  dumbbell: Dumbbell,
  coffee: Coffee,
  baby: Baby,
  briefcase: BriefcaseBusiness,
  "arrow-down": ArrowDownLeft,
  tag: Tag,
};

/** A category's round token (old CategoryTile): white glyph on its colour; `transfer` draws the graphite swap. */
export function CategoryToken({ category, transfer = false, size = 44 }: { category?: Pick<Category, "icon" | "color"> | null; transfer?: boolean; size?: number }) {
  const Icon = transfer ? ArrowLeftRight : CATEGORY_ICON_COMPONENTS[category?.icon ?? "tag"];
  const color = rowColors[transfer ? "graphite" : (category?.color ?? "graphite")];
  return (
    <View
      importantForAccessibility="no-hide-descendants"
      style={{ width: size, height: size, borderRadius: size / 2, backgroundColor: color, alignItems: "center", justifyContent: "center" }}
    >
      <Icon size={size * 0.48} color={fixed.white} strokeWidth={2.2} />
    </View>
  );
}
