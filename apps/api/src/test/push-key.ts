// A throwaway RSA key and a fake Google for push tests (never imported by the Worker). The key exists only in memory.

const b64 = (bytes: ArrayBuffer) => btoa(String.fromCharCode(...new Uint8Array(bytes)));

/** A key pair made now: the PKCS#8 PEM (real newlines) and the public key to verify with. */
export async function generateTestKey(): Promise<{ pem: string; publicKey: CryptoKey }> {
  const pair = (await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
  const body = b64((await crypto.subtle.exportKey("pkcs8", pair.privateKey)) as ArrayBuffer).match(/.{1,64}/g)?.join("\n") ?? "";
  return { pem: `-----BEGIN PRIVATE KEY-----\n${body}\n-----END PRIVATE KEY-----\n`, publicKey: pair.publicKey };
}

/** The same PEM as an env value holds it: newlines escaped as backslash-n. */
export async function testPrivateKey(): Promise<string> {
  return (await generateTestKey()).pem.replace(/\n/g, "\\n");
}

export type FakeGoogle = { fetch: typeof fetch; tokenCalls: number; sent: { token: string; data: Record<string, string>; android: Record<string, string> }[]; bodies: string[] };

/**
 * Stands in for Google: the OAuth exchange answers with an access token; a send answers by the device token's prefix
 * (`dead-` 404, `bad-` 400 about the token, `mismatch-` 403 sender id mismatch, `forbidden-` 403, `down-` 503, `busy-` 429, anything else 200).
 */
export function fakeGoogle(): FakeGoogle {
  const g: FakeGoogle = {
    tokenCalls: 0,
    sent: [],
    bodies: [],
    fetch: (async (url: string | URL | Request, init?: RequestInit) => {
      const href = String(url);
      if (href.startsWith("https://oauth2.googleapis.com/token")) {
        g.tokenCalls++;
        return new Response(JSON.stringify({ access_token: "fake-access-token", expires_in: 3600 }), { status: 200 });
      }
      const body = JSON.parse(String(init?.body)) as { message: { token: string; data: Record<string, string>; android: Record<string, string> } };
      g.sent.push(body.message);
      g.bodies.push(String(init?.body));
      const token = body.message.token;
      if (token.startsWith("dead-")) return new Response(JSON.stringify({ error: { status: "NOT_FOUND" } }), { status: 404 });
      if (token.startsWith("bad-")) return new Response(JSON.stringify({ error: { status: "INVALID_ARGUMENT", message: "The registration token is not a valid FCM registration token" } }), { status: 400 });
      if (token.startsWith("mismatch-")) return new Response(JSON.stringify({ error: { status: "PERMISSION_DENIED", message: "SenderId mismatch", details: [{ errorCode: "SENDER_ID_MISMATCH" }] } }), { status: 403 });
      if (token.startsWith("forbidden-")) return new Response(JSON.stringify({ error: { status: "PERMISSION_DENIED" } }), { status: 403 });
      if (token.startsWith("down-")) return new Response("{}", { status: 503 });
      if (token.startsWith("busy-")) return new Response("{}", { status: 429 });
      return new Response("{}", { status: 200 });
    }) as typeof fetch,
  };
  return g;
}
