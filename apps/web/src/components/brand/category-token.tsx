import type { Category, CategoryIcon } from "@trace/shared/categories";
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
  Landmark,
  type LucideIcon,
  PawPrint,
  PiggyBank,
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
} from "lucide-react";
import { cn } from "@/lib/utils";

/** Lucide icon for each category icon key (same keys as the mobile app). */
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
  "piggy-bank": PiggyBank,
  landmark: Landmark,
};

/**
 * A category's round token (old CategoryTile/RowIcon): white glyph on its
 * colour. Transfers have no category: pass `transfer` for the graphite swap.
 */
export function CategoryToken({
  category,
  transfer = false,
  className,
}: {
  category?: Pick<Category, "icon" | "color"> | null;
  transfer?: boolean;
  className?: string;
}) {
  const Icon = transfer ? ArrowLeftRight : CATEGORY_ICON_COMPONENTS[category?.icon ?? "tag"];
  const color = transfer ? "graphite" : (category?.color ?? "graphite");
  return (
    <span
      aria-hidden="true"
      className={cn("grid size-11 shrink-0 place-items-center rounded-full text-white", className)}
      style={{ backgroundColor: `var(--t-row-${color})` }}
    >
      <Icon className="size-1/2" strokeWidth={2.2} />
    </span>
  );
}
