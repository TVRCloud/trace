// Writes the account emails (ADR 0034) to files for a look in a browser or a test send.
// Usage, from apps/api: node scripts/preview-mail.ts <out-dir> [to-address]
import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { resetPasswordEmail, resetPasswordLink, verifyEmailEmail, verifyEmailLink } from "../src/lib/mail/templates.ts";

const [outDir, to = "person@example.com"] = process.argv.slice(2);
if (!outDir) throw new Error("Usage: node scripts/preview-mail.ts <out-dir> [to-address]");

const APP = "https://trace.example.com";
// A token as long as Better Auth's, so a long link's wrapping shows.
const TOKEN = "preview-0123456789abcdefghijklmnopqrstuvwxyzABCDEFGH";
const mails = {
  reset: resetPasswordEmail(resetPasswordLink(APP, TOKEN), to),
  verify: verifyEmailEmail(verifyEmailLink(APP, TOKEN), to),
};

mkdirSync(outDir, { recursive: true });
for (const [name, mail] of Object.entries(mails)) {
  writeFileSync(join(outDir, `${name}.html`), mail.html);
  writeFileSync(join(outDir, `${name}.txt`), mail.text);
  console.log(`${name}: ${mail.subject} (${Buffer.byteLength(mail.html)} bytes HTML)`);
}
