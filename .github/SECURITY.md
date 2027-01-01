<!-- SPDX-License-Identifier: EUPL-1.2 -->
# Security policy

## Supported versions

Security fixes go into the latest release of each chart: upgrade to it to get a fix.

## Reporting a vulnerability

Please do not open a public issue, pull request or discussion for a vulnerability. Report it privately through GitHub, in the repository it belongs to:

- a chart, such as a permission too wide or a secret exposed by a template: [report it here](https://github.com/Alvenia-AM/helm-charts/security/advisories/new);
- Alvenia itself, its server or its container image: [report it to Alvenia](https://github.com/Alvenia-AM/alvenia/security/advisories/new).

When in doubt, report it here. Describe the affected version, the values needed, the steps to reproduce and the impact you observed. A proof of concept helps, but is not required.

## What happens next

- You get a first answer within 14 days, saying whether the report is accepted.
- An accepted vulnerability is fixed in a private fork of the advisory, then released; the release notes and the GitHub security advisory name it, with a CVE identifier when it qualifies.
- You are credited in the advisory, unless you ask not to be.
- Please keep the vulnerability private until the fixed release is published, or until 90 days after your report, whichever comes first.
