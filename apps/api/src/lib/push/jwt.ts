// Service-account JWT for Google's OAuth token endpoint (RS256 through WebCrypto), about 40 lines instead of a
// dependency. Importing the key is the costly step, so the imported key is kept for the isolate's life.

const b64url = (bytes: Uint8Array): string => {
  let text = "";
  for (const b of bytes) text += String.fromCharCode(b);
  return btoa(text).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};
const encodeJson = (value: unknown) => b64url(new TextEncoder().encode(JSON.stringify(value)));

/** The PKCS#8 bytes of a PEM secret. The secret may hold real newlines or the two characters `\n` (env files and dashboards). */
export function pemToDer(pem: string): Uint8Array<ArrayBuffer> {
  const body = pem
    .replace(/\\n/g, "\n")
    .replace(/-----(BEGIN|END) PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const bin = atob(body);
  return Uint8Array.from(bin, (c) => c.charCodeAt(0));
}

let cachedKey: { pem: string; key: CryptoKey } | null = null;

async function signingKey(pem: string): Promise<CryptoKey> {
  if (cachedKey?.pem === pem) return cachedKey.key;
  const key = await crypto.subtle.importKey("pkcs8", pemToDer(pem), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  cachedKey = { pem, key };
  return key;
}

export type JwtClaims = { iss: string; scope: string; aud: string; iat: number; exp: number };

/** `header.claims.signature`, signed with the service account's private key. */
export async function signJwt(claims: JwtClaims, privateKeyPem: string): Promise<string> {
  const input = `${encodeJson({ alg: "RS256", typ: "JWT" })}.${encodeJson(claims)}`;
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", await signingKey(privateKeyPem), new TextEncoder().encode(input));
  return `${input}.${b64url(new Uint8Array(signature))}`;
}
