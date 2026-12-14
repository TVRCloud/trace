import { CreditCard, Landmark } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { Button } from "@/components/ui/button";

/** What the Accounts list says when the filter hides everything (states.md: filtered to nothing): why, then the one way forward, with Show all beside it. */
export function FilteredEmpty({ filter, onAddCard, onAddAccount, onShowAll }: { filter: "cards" | "banks"; onAddCard: () => void; onAddAccount: () => void; onShowAll: () => void }) {
  const cards = filter === "cards";
  return (
    <EmptyState
      layout="inline"
      icon={cards ? CreditCard : Landmark}
      title={cards ? "No credit cards yet" : "No bank, cash or wallet accounts yet"}
      body={cards ? "Add a card to see what you owe and when it's due." : "Add a bank account, cash or a wallet to see where your money is."}
      action={
        <div className="flex flex-wrap items-center gap-2">
          <Button onClick={cards ? onAddCard : onAddAccount}>{cards ? "Add a card" : "Add an account"}</Button>
          <Button variant="ghost" onClick={onShowAll}>
            Show all
          </Button>
        </div>
      }
    />
  );
}
