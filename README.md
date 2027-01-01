# Alvenia Helm charts

[![CI](https://github.com/Alvenia-AM/helm-charts/actions/workflows/ci.yml/badge.svg)](https://github.com/Alvenia-AM/helm-charts/actions/workflows/ci.yml) [![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/Alvenia-AM/helm-charts/badge)](https://scorecard.dev/viewer/?uri=github.com/Alvenia-AM/helm-charts) [![OpenSSF Best Practices](https://www.bestpractices.dev/projects/19155/badge)](https://www.bestpractices.dev/projects/19155) [![License: EUPL-1.2](https://img.shields.io/badge/license-EUPL--1.2-blue)](LICENSE) [![CLA assistant](https://cla-assistant.io/readme/badge/Alvenia-AM/helm-charts)](https://cla-assistant.io/Alvenia-AM/helm-charts)

Official Helm charts of [Alvenia](https://github.com/Alvenia-AM/alvenia), the European artifact repository manager: it stores, proxies and serves build artifacts and packages, as an alternative to Sonatype Nexus and JFrog Artifactory.

| Chart                     | Installs                                                             |
|---------------------------|----------------------------------------------------------------------|
| [alvenia](charts/alvenia) | Alvenia: `serve`, `worker` and the schema migrations of each upgrade |

**No version is published yet**: until then, install the chart from a clone of this repository.

## Where to ask

| Subject                                      | Place                                                            |
|----------------------------------------------|------------------------------------------------------------------|
| A chart: its templates, values, installation | [Issues](https://github.com/Alvenia-AM/helm-charts/issues)       |
| Alvenia itself: formats, API, web interface  | [Alvenia's issues](https://github.com/Alvenia-AM/alvenia/issues) |
| A vulnerability                              | [SECURITY.md](.github/SECURITY.md), never a public issue         |

Contributions are welcome: [CONTRIBUTING.md](.github/CONTRIBUTING.md) says how, and every participant follows the [code of conduct](.github/CODE_OF_CONDUCT.md).

## License

[EUPL-1.2](LICENSE), like Alvenia. Contributions are accepted under the [Contributor License Agreement](https://github.com/Alvenia-AM/alvenia/blob/main/.github/CLA.md) of Alvenia.
