<!-- SPDX-License-Identifier: EUPL-1.2 -->
# Changelog of the alvenia chart

Every notable change of the chart is listed here, newest first, in the format of [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html) and are those of the chart, not of Alvenia: until 1.0.0, a minor version may break compatibility, and its notes say how.

## [Unreleased]

## [0.1.0-rc.1] - 2027-01-02

### Added

- First version of the chart: `serve` and `worker`, the two steps of the schema migrations run by hooks, an optional Job creating the first administrator, a volume or S3 for the artifacts, an HTTPRoute with an optional ListenerSet, or an Ingress, autoscaling of `serve` and a disruption budget.
