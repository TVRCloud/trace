/** One frame of a Sentry stack trace. */
export type StackFrame = { function?: string; filename?: string; lineno?: number; colno?: number; in_app: boolean };

const V8_FRAME = /^\s*at (?:(.+?) \()?(.+?):(\d+):(\d+)\)?$/;

/**
 * V8 stack text into Sentry frames, oldest call first (Sentry's order).
 * Lines that don't parse are skipped; frames from dependencies are marked
 * not in-app so grouping uses our code.
 */
export function parseStack(stack: string | undefined): StackFrame[] {
  if (!stack) return [];
  const frames: StackFrame[] = [];
  for (const line of stack.split("\n").slice(1, 51)) {
    const m = V8_FRAME.exec(line);
    if (!m) continue;
    const filename = m[2]!;
    frames.push({
      function: m[1] || undefined,
      filename,
      lineno: Number(m[3]),
      colno: Number(m[4]),
      in_app: !/node_modules|\bnode:/.test(filename),
    });
  }
  return frames.reverse();
}
