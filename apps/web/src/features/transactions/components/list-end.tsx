import { Button } from "@/components/ui/button";

/** The foot of the list: loading, Retry when the next page failed, or "That's everything". */
export function ListEnd({ loading, more, failed, retry }: { loading: boolean; more: boolean; failed: boolean; retry: () => void }) {
  if (loading) return <>Loading more…</>;
  if (failed)
    return (
      <span role="alert" className="inline-flex flex-wrap items-center justify-center gap-2">
        Couldn't load more transactions.
        <Button variant="secondary" size="sm" onClick={retry}>
          Retry
        </Button>
      </span>
    );
  return more ? null : <>That's everything</>;
}
