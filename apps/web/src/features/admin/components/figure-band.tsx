import { Link, type LinkProps } from "@tanstack/react-router";
import type { CSSProperties, ReactNode } from "react";
import { CardError } from "@/components/feedback/card-error";
import { Card } from "@/components/layout/card";
import { SkeletonText } from "@/components/ui/skeleton-text";
import { cn } from "@/lib/utils";

export type Figure = {
  label: string;
  /** The figure, already formatted. */
  value: string;
  /** One quiet line of comparison; leave it out when the figure says enough. */
  note?: string;
  /** Where to act on it: the whole cell becomes the link. */
  to?: LinkProps["to"];
  search?: { tab: "queue" };
};

const CELL = "flex h-full flex-col gap-1 px-5 py-4";

function Cell({ figure }: { figure: Figure }) {
  const body = (
    <>
      <p className="text-footnote text-ink2">{figure.label}</p>
      <p className="tabular font-display text-title2">{figure.value}</p>
      {figure.note ? <p className="tabular text-footnote text-ink2">{figure.note}</p> : null}
    </>
  );
  if (!figure.to) return <div className={CELL}>{body}</div>;
  return (
    <Link to={figure.to} {...(figure.search ? { search: figure.search } : {})} className={cn(CELL, "outline-none transition-colors hover:bg-card2/60 focus-visible:ring-3 focus-visible:ring-ring/40 focus-visible:ring-inset")}>
      {body}
    </Link>
  );
}

/**
 * The page's figures in one card, split into cells by hairlines: a label, the figure in Bricolage and at most one quiet
 * line. The cells split evenly: two to a row on a phone, then (from a 28rem card) the count halved rounded up (5 is 3 and 2, the last row stretching), all in one row from 48rem; the hairlines are each cell's top and left edge, with the
 * first row and column pulled out of sight, so any number of cells divides cleanly. Loading keeps the cells' height.
 */
export function FigureBand({ label, figures, state, error, onRetry, retrying = false }: { label: string; figures: readonly Figure[]; state: "ready" | "loading" | "error"; error?: unknown; onRetry: () => void; retrying?: boolean }) {
  let content: ReactNode;
  if (state === "error") {
    content = <CardError error={error} what={`load ${label.toLowerCase()}`} onRetry={onRetry} retrying={retrying} className="m-3" />;
  } else {
    content = (
      <ul
        className="-mt-px -ml-px flex flex-wrap [--per:2] @md:[--per:var(--mid)] @3xl:[--per:var(--all)]"
        style={{ "--all": figures.length, "--mid": figures.length <= 3 ? figures.length : Math.ceil(figures.length / 2) } as CSSProperties}
      >
        {figures.map((f) => (
          <li key={f.label} className="min-w-0 grow basis-[calc(100%/var(--per)-0.02rem)] border-t border-l border-line2">
            {state === "loading" ? (
              <div className={CELL}>
                <p className="text-footnote text-ink2">{f.label}</p>
                <p className="font-display text-title2">
                  <SkeletonText>0,000</SkeletonText>
                </p>
                <p className="text-footnote">
                  <SkeletonText>Joined this week</SkeletonText>
                </p>
              </div>
            ) : (
              <Cell figure={f} />
            )}
          </li>
        ))}
      </ul>
    );
  }
  return (
    <Card padding="none" aria-label={label} aria-busy={state === "loading"} className="@container overflow-hidden">
      {state === "loading" ? (
        <span className="sr-only" role="status">
          Loading {label.toLowerCase()}
        </span>
      ) : null}
      {content}
    </Card>
  );
}
