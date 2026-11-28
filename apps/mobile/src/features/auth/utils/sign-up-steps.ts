/** The create-account flow, one question per step (Copilot Money / Monzo style). */
export const SIGN_UP_STEPS = [
  { field: "name", title: "What should we call you?", subtitle: "Your first name is enough." },
  { field: "email", title: "What's your email?", subtitle: "You'll sign in with it. We never share it." },
  { field: "password", title: "Create a password", subtitle: "It protects every rupee you track." },
] as const;

export type SignUpField = (typeof SIGN_UP_STEPS)[number]["field"];

/** The step that asks for a field, so an error from the server sends the person back to it. */
export function stepOfField(field: string): number {
  const i = SIGN_UP_STEPS.findIndex((s) => s.field === field);
  return i === -1 ? SIGN_UP_STEPS.length - 1 : i;
}

/** The earliest step among fields that have errors, or undefined when none do. */
export function firstErrorStep(fields: readonly string[]): number | undefined {
  if (fields.length === 0) return undefined;
  return Math.min(...fields.map(stepOfField));
}
