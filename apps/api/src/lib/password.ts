// Password hashing that fits the Workers Free plan (10 ms CPU per request).
// Better Auth's default scrypt runs in JavaScript and goes over that limit, so
// this uses PBKDF2-SHA256 from WebCrypto, which runs natively (ADR 0009).
//
// Stored format: pbkdf2_sha256$<iterations>$<salt base64>$<hash base64>
// The iteration count is stored with each hash, so raising ITERATIONS later
// keeps old hashes verifiable.

/**
 * Highest count that stays within the free-plan CPU budget. OWASP asks for 600,000 (PBKDF2-SHA256), which is about
 * 48 ms of CPU here (measured: 60k is about 4.8 ms, 120k about 8.3 ms, 210k about 14.5 ms on a laptop) against a
 * 10 ms request that already spends most of it on Better Auth and D1, so 60k stays (ADR 0009 amendment). Raising
 * this number is enough: sign-in rehashes older hashes (`needsRehash`).
 */
export const ITERATIONS = 60_000;

const ALGORITHM = "pbkdf2_sha256";
const SALT_BYTES = 16;
const HASH_BITS = 256;

const encoder = new TextEncoder();

function toBase64(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes));
}

function fromBase64(text: string): Uint8Array {
  return Uint8Array.from(atob(text), (char) => char.charCodeAt(0));
}

async function derive(password: string, salt: Uint8Array, iterations: number): Promise<Uint8Array> {
  const key = await crypto.subtle.importKey("raw", encoder.encode(password), "PBKDF2", false, [
    "deriveBits",
  ]);
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", hash: "SHA-256", salt: salt as BufferSource, iterations },
    key,
    HASH_BITS,
  );
  return new Uint8Array(bits);
}

/** Compares in time that doesn't depend on where the bytes differ. */
function constantTimeEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i]! ^ b[i]!;
  return diff === 0;
}

export async function hashPassword(password: string, iterations = ITERATIONS): Promise<string> {
  const salt = crypto.getRandomValues(new Uint8Array(SALT_BYTES));
  const hash = await derive(password, salt, iterations);
  return `${ALGORITHM}$${iterations}$${toBase64(salt)}$${toBase64(hash)}`;
}

export async function verifyPassword({
  hash,
  password,
}: {
  hash: string;
  password: string;
}): Promise<boolean> {
  const [algorithm, iterationsText, saltText, hashText] = hash.split("$");
  const iterations = Number(iterationsText);
  if (algorithm !== ALGORITHM || !Number.isInteger(iterations) || iterations < 1 || !saltText || !hashText) {
    return false;
  }
  const expected = fromBase64(hashText);
  const actual = await derive(password, fromBase64(saltText), iterations);
  return constantTimeEqual(actual, expected);
}

/** True when a stored hash uses fewer iterations than now (or is not ours): rehash it after a successful sign-in. */
export function needsRehash(hash: string, iterations = ITERATIONS): boolean {
  const [algorithm, iterationsText] = hash.split("$");
  const stored = Number(iterationsText);
  return algorithm === ALGORITHM && Number.isInteger(stored) && stored < iterations;
}
