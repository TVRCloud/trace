# Security policy

## Reporting a vulnerability

Please **don't open a public issue** for security problems.

Report privately through GitHub: **Security** tab → **Report a vulnerability** ([private vulnerability reporting](https://docs.github.com/en/code-security/security-advisories/guidance-on-reporting-and-writing-information-about-vulnerabilities/privately-reporting-a-security-vulnerability)). Include steps to reproduce and the impact you see.

You'll get a reply within 7 days. Fixes ship in the next release, and the advisory is published once users can update.

## Supported versions

Only the latest release is supported.

## Scope notes

- Env files in this repo are encrypted with dotenvx; the private keys are never committed. A decrypted secret found anywhere is in scope.
- Automated scanners: secret scanning with push protection, Dependabot, and CodeQL run on this repo.
