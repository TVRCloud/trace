/**
 * Eager stand-in for the error screens when their own code file is gone after
 * a deploy and one reload didn't fix it. Plain markup so it needs no other chunk.
 */
export function UpdateFallback() {
  return (
    <section role="alert" className="mx-auto flex max-w-[44ch] flex-col items-center gap-3 px-6 py-[clamp(3rem,10vh,6rem)] text-center">
      <p className="text-title2">Trace was updated. Reload the page.</p>
      <button
        type="button"
        onClick={() => window.location.reload()}
        className="rounded-md bg-primary px-4 py-2 text-body-sm text-primary-foreground focus-visible:outline-2 focus-visible:outline-offset-2"
      >
        Reload
      </button>
    </section>
  );
}
