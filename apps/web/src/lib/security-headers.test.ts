import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const read = (path: string) => readFileSync(new URL(path, import.meta.url), "utf8");

describe("security headers", () => {
  const headers = read("../../public/_headers");

  it("allows the inline theme script in index.html by hash", () => {
    const html = read("../../index.html");
    // Case-insensitive and attribute-tolerant, so a second inline script can't slip past; files loaded by src don't count.
    const inline = [...html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script[^>]*>/gi)].filter((m) => !/\bsrc\s*=/i.test(m[1]!));
    expect(inline).toHaveLength(1);
    const hash = createHash("sha256").update(inline[0]![2]!).digest("base64");
    expect(headers).toContain(`'sha256-${hash}'`);
  });

  it("sets the baseline headers", () => {
    for (const name of ["Content-Security-Policy", "X-Frame-Options", "X-Content-Type-Options", "Referrer-Policy", "Strict-Transport-Security"]) {
      expect(headers).toContain(`${name}:`);
    }
    expect(headers).toContain("frame-ancestors 'none'");
  });

  /** The indented header lines under one path line of _headers. */
  const blockFor = (path: string) => {
    const lines = headers.split("\n");
    const start = lines.indexOf(path);
    if (start < 0) return "";
    const block: string[] = [];
    for (const line of lines.slice(start + 1)) {
      if (!/^\s/.test(line)) break;
      block.push(line.trim());
    }
    return block.join("\n");
  };

  it("isolates the page and caches only the hashed assets for good", () => {
    expect(headers).toContain("Cross-Origin-Opener-Policy:");
    expect(headers).toContain("Cross-Origin-Resource-Policy: same-origin");
    expect(headers).toMatch(/\/assets\/\*\n\s+Cache-Control: public, max-age=31536000, immutable/);
    // Never the whole site: index.html must always be fetched fresh.
    expect(blockFor("/*")).not.toContain("Cache-Control:");
  });
});
