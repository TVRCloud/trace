import { Link } from "@tanstack/react-router";
import type { Account } from "@trace/shared/accounts";
import { formatWhole } from "@trace/shared/money";
import { ChevronRight } from "lucide-react";
import { Panel } from "@/components/layout/panel";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { accountFigure } from "../utils/account-figure";
import { FirstStep } from "./first-step";

/**
 * "Find out what you can spend today": the first steps for someone new (an account, the monthly pay, a first payment,
 * and, not counted, the Android app). The next step left to do has the strong button.
 */
export function FirstStepsCard({ account, hasPay, hasPayment, onAddPay, onHide }: { account: Account | undefined; hasPay: boolean; hasPayment: boolean; onAddPay: () => void; onHide: () => void }) {
  const { openNewEntry } = useShell();
  const { mask } = useHideBalance();
  const done = [Boolean(account), hasPay, hasPayment];
  const next = done.indexOf(false);
  const variant = (step: number) => (step === next ? "default" : "secondary");
  return (
    <Panel aria-labelledby="home-first-steps">
      <div className="flex flex-wrap items-end justify-between gap-x-6 gap-y-2 pb-4">
        <div className="min-w-0 flex-1 basis-72">
          <h2 id="home-first-steps" className="font-display text-title2 font-extrabold text-ink">
            Find out what you can spend today
          </h2>
          <p className="mt-2 max-w-[60ch] text-body-sm text-ink2">Tell Trace what you have and what you earn. It keeps track of what you spend and shows what is left.</p>
        </div>
        <p className="tabular text-footnote font-semibold text-ink2">{done.filter(Boolean).length} of {done.length} done</p>
      </div>
      <ol>
        <FirstStep
          number={1}
          title="Add where your money is"
          body={account ? `${account.name}, ${mask(accountFigure(account, formatWhole))}` : "A bank account, cash or a card, with what is in it now."}
          done={done[0]}
          next={next === 0}
          action={
            account ? (
              <TextLink to="/accounts" search={{ add: "bank" }} size="footnote" className="pointer-coarse:min-h-11">
                Add another
                <ChevronRight aria-hidden="true" />
              </TextLink>
            ) : (
              <Button variant={variant(0)} asChild>
                <Link to="/accounts" search={{ add: "bank" }}>
                  Add an account
                </Link>
              </Button>
            )
          }
        />
        <FirstStep
          number={2}
          title="Tell Trace your monthly pay"
          body="The amount that reaches your bank. Trace turns it into a daily amount."
          done={done[1]}
          next={next === 1}
          action={
            hasPay ? null : (
              <Button variant={variant(1)} onClick={onAddPay}>
                Add my pay
              </Button>
            )
          }
        />
        <FirstStep
          number={3}
          title="Add your first payment"
          body="Anything you bought today. It takes a few seconds."
          done={done[2]}
          next={next === 2}
          action={
            hasPayment ? null : (
              <Button variant={variant(2)} onClick={() => openNewEntry({ type: "expense" })}>
                Add a payment
              </Button>
            )
          }
        />
        <FirstStep
          number={4}
          title="Let payments add themselves"
          body="The Android app reads your bank texts on your phone, so you type less."
          optional
          action={
            <Button variant="secondary" asChild>
              <Link to="/get-app">Get the Android app</Link>
            </Button>
          }
        />
      </ol>
      <div className="border-t border-line2 pt-2">
        <Button variant="ghost" className="-ml-3 text-footnote text-ink2" onClick={onHide}>
          Hide these steps
        </Button>
      </div>
    </Panel>
  );
}
