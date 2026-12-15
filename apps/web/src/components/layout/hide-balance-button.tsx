import { Eye, EyeOff } from "lucide-react";
import { HeaderButton } from "@/components/layout/header-button";
import { useHideBalance } from "@/hooks/use-hide-balance";

/** Hide balance: swaps every amount on the page for dots (a switch; it lasts on this device). */
export function HideBalanceButton() {
  const { hidden, toggle } = useHideBalance();
  const Icon = hidden ? EyeOff : Eye;
  return (
    <HeaderButton onClick={toggle} aria-pressed={hidden} aria-label="Hide balance" title={hidden ? "Show balance" : "Hide balance"}>
      <Icon className="size-5" strokeWidth={1.9} aria-hidden="true" />
    </HeaderButton>
  );
}
