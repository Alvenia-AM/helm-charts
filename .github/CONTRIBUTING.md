<!-- SPDX-License-Identifier: EUPL-1.2 -->
# Contributing to the Alvenia Helm charts

Thank you for helping. Bugs and ideas about the charts go to the [issues](https://github.com/Alvenia-AM/helm-charts/issues), with the templates provided, and those about Alvenia itself to [its own repository](https://github.com/Alvenia-AM/alvenia/issues); vulnerabilities never go to an issue: follow [SECURITY.md](SECURITY.md). Everything written in the project, code, commits, pull requests and discussions, is in English, and every participant follows the [code of conduct](CODE_OF_CONDUCT.md).

## Contributor License Agreement

The charts are published under the [EUPL-1.2](../LICENSE), and Alvenia is also offered under commercial terms. To accept your pull request, we need your agreement to the [Alvenia Contributor License Agreement](https://github.com/Alvenia-AM/alvenia/blob/main/.github/CLA.md), which covers everything SOBER-IT publishes under the name Alvenia: you keep the copyright of your work and grant SOBER-IT the licences to distribute it under both. You sign it with your GitHub account on [CLA Assistant](https://cla-assistant.io), through the link posted on your pull request. If you contribute as part of your job, your employer must agree too: either it waives its rights on your contributions, or it accepts the CLA as a company, as its section 7 describes.

## Making a change

1. Open an issue first for anything beyond a small fix, so the approach is agreed before you write it.
2. Fork the repository and create a branch from `main`.
3. Write the change with its tests: a fix comes with a test that fails without it.
4. Run the checks locally:
   - `helm lint charts/alvenia --strict -f charts/alvenia/tests/values.yaml`;
   - the unit tests of the templates: `docker run --rm -u "$(id -u)" -e HOME=/tmp -v "$PWD/charts:/apps" helmunittest/helm-unittest:4.3.2-1.3.0 alvenia`;
   - the installation and the upgrade on a throwaway [kind](https://kind.sigs.k8s.io) cluster, deleted afterwards: `test/install.sh`;
   - the licence headers: `docker run --rm -v "$PWD:/data:ro" fsfe/reuse:6 lint`.
5. Add a line under `[Unreleased]` in the `CHANGELOG.md` of the chart when its users can see the change.
6. Open a pull request against `main` and fill in its template. The CI must pass.

## Conventions

- Commit messages and pull request titles follow `type(scope): imperative subject`, with `feat`, `fix`, `refactor`, `test`, `doc`, `ci`, `build`, `chore` or `perf` as type.
<!-- REUSE-IgnoreStart -->
- Every source file starts with `SPDX-License-Identifier: EUPL-1.2` in a comment.
<!-- REUSE-IgnoreEnd -->
- Pull requests are merged by rebase: each commit lands on `main` as you wrote it, so each one stands on its own.

## Releasing a chart

In a pull request, set `version` in `Chart.yaml` and rename `[Unreleased]` to that version in `CHANGELOG.md`. Once merged, push the tag `alvenia-<version>`: the chart is published on `ghcr.io/alvenia-am/charts`, signed by cosign. A release candidate, such as `1.2.0-rc.1`, is published the same way, but Helm does not install it unless asked to.
