import { describe, expect, it } from "vitest";
import { generateTestKey } from "../../test/push-key";
import { pemToDer, signJwt } from "./jwt";

// The service-account JWT, signed with a key made for the test (never a real one).

const unb64url = (text: string) => Uint8Array.from(atob(text.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));

const claims = { iss: "svc@proj.iam.gserviceaccount.com", scope: "https://www.googleapis.com/auth/firebase.messaging", aud: "https://oauth2.googleapis.com/token", iat: 1_800_000_000, exp: 1_800_003_600 };

describe("signJwt", () => {
  it("makes an RS256 token whose signature verifies with the public key", async () => {
    const { publicKey, pem } = await generateTestKey();
    const jwt = await signJwt(claims, pem);
    const [header, body, signature] = jwt.split(".") as [string, string, string];
    expect(JSON.parse(new TextDecoder().decode(unb64url(header)))).toEqual({ alg: "RS256", typ: "JWT" });
    expect(JSON.parse(new TextDecoder().decode(unb64url(body)))).toEqual(claims);
    expect(jwt).not.toMatch(/[+/=]/);
    expect(await crypto.subtle.verify("RSASSA-PKCS1-v1_5", publicKey, unb64url(signature), new TextEncoder().encode(`${header}.${body}`))).toBe(true);
  });

  it("reads a key whose newlines are escaped as backslash-n, as an env value holds it", async () => {
    const { pem } = await generateTestKey();
    const escaped = pem.replace(/\n/g, "\\n");
    expect(escaped).not.toContain("\n");
    expect(pemToDer(escaped)).toEqual(pemToDer(pem));
    expect((await signJwt(claims, escaped)).split(".")).toHaveLength(3);
  });

  it("refuses a key that is not PKCS#8", async () => {
    await expect(signJwt(claims, "-----BEGIN PRIVATE KEY-----\nAAAA\n-----END PRIVATE KEY-----")).rejects.toThrow();
  });
});
