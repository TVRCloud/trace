import { Wallet } from "lucide-react-native";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { EmptyState } from "@/components/ui/empty-state";

/** Accounts tab (placeholder until accounts arrive). */
export function AccountsScreen() {
  return (
    <LargeTitleScreen title="Accounts" showProfile>
      <EmptyState
        icon={Wallet}
        title="No accounts yet"
        body="Your bank accounts, cards, cash and wallets, with balances worked out from what you spend."
      />
    </LargeTitleScreen>
  );
}
