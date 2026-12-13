/** The question when saves are still waiting at sign-out ("1 save hasn't", "3 saves haven't"). */
export function signOutQuestion(waiting: number): string {
  return waiting === 1 ? "1 save hasn't been sent. Sign out anyway?" : `${waiting} saves haven't been sent. Sign out anyway?`;
}

/** What to say after "Send now" when some saves are still waiting. */
export function stillWaitingText(waiting: number): string {
  return waiting === 1 ? "1 save is still waiting. Check your connection, or sign out anyway and lose it." : `${waiting} saves are still waiting. Check your connection, or sign out anyway and lose them.`;
}
