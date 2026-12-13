import { describe, expect, it } from "vitest";
import { ITERATIONS, hashPassword, needsRehash, verifyPassword } from "./password";

describe("password hashing", () => {
  it("stores algorithm, iterations, salt and hash", async () => {
    const hash = await hashPassword("correct horse battery");
    const [algorithm, iterations, salt, digest] = hash.split("$");
    expect(algorithm).toBe("pbkdf2_sha256");
    expect(Number(iterations)).toBe(ITERATIONS);
    expect(salt).toBeTruthy();
    expect(digest).toBeTruthy();
  });

  it("verifies the right password and rejects a wrong one", async () => {
    const hash = await hashPassword("correct horse battery");
    expect(await verifyPassword({ hash, password: "correct horse battery" })).toBe(true);
    expect(await verifyPassword({ hash, password: "correct horse batterY" })).toBe(false);
  });

  it("uses a new salt every time", async () => {
    const a = await hashPassword("same password");
    const b = await hashPassword("same password");
    expect(a).not.toBe(b);
  });

  it("still verifies hashes made with a different iteration count", async () => {
    const old = await hashPassword("pw-1234567890", 1_000);
    expect(old.split("$")[1]).toBe("1000");
    expect(await verifyPassword({ hash: old, password: "pw-1234567890" })).toBe(true);
    expect(await verifyPassword({ hash: old, password: "pw-0000000000" })).toBe(false);
  });

  it("rejects malformed hashes", async () => {
    for (const hash of ["", "scrypt$1$a$b", "pbkdf2_sha256$x$a$b", "pbkdf2_sha256$0$a$b"]) {
      expect(await verifyPassword({ hash, password: "anything" })).toBe(false);
    }
  });

  it("flags hashes with fewer iterations than now, and only those", async () => {
    expect(needsRehash(await hashPassword("pw-1234567890", 1_000))).toBe(true);
    expect(needsRehash(await hashPassword("pw-1234567890"))).toBe(false);
    expect(needsRehash(await hashPassword("pw-1234567890", ITERATIONS + 1))).toBe(false);
    expect(needsRehash("pbkdf2_sha256$1000$a$b", 2_000)).toBe(true);
    expect(needsRehash("scrypt$1$a$b")).toBe(false);
  });
});
