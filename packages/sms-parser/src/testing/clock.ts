// Node, Hermes and Workers all have performance.now(), but the package's lib (ES2023, no DOM) does not type it.
const clock = (globalThis as unknown as { performance: { now(): number } }).performance;

/** Milliseconds from an arbitrary start, for the tests that check a long message parses fast. */
export function now(): number {
  return clock.now();
}
