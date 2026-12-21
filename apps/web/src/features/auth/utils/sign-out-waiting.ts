/** The question when entries are still waiting at sign-out ("1 entry hasn't", "3 entries haven't"). */
export function signOutQuestion(waiting: number): string {
  return waiting === 1 ? "1 entry hasn't been sent. Sign out anyway?" : `${waiting} entries haven't been sent. Sign out anyway?`;
}

/** What to say after "Send now" when some entries are still waiting. */
export function stillWaitingText(waiting: number): string {
  return waiting === 1 ? "1 entry is still waiting. Check your connection, or sign out anyway and lose it." : `${waiting} entries are still waiting. Check your connection, or sign out anyway and lose them.`;
}
