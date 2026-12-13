// The mark every push carries (data key `u`): the first 16 hex characters (lowercase) of the SHA-256 of the
// recipient's user id. The phone drops a push whose mark is not its signed-in user's, so a token left on a phone after
// someone else signed in there never shows another person's alert. The Dart app pins the same values with
// push-user-mark-golden.json.

// This package builds without DOM or Node types; WebCrypto exists in every runtime that uses it (Workers, Node, browsers).
declare const crypto: { subtle: { digest(algorithm: string, data: Uint8Array): Promise<ArrayBuffer> } };
declare class TextEncoder {
  encode(input: string): Uint8Array;
}

export async function pushUserMark(userId: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(userId));
  return Array.from(new Uint8Array(digest).subarray(0, 8), (b) => b.toString(16).padStart(2, "0")).join("");
}
