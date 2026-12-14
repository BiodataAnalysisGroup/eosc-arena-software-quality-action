# EOSC Arena software quality action

A GitHub Action that checks research software against the
[EVERSE research software quality indicators](https://everse.software/indicators/website/indicators.html)
using [resqui](https://github.com/BiodataAnalysisGroup/QualityPipelines). It runs
on every push or pull request, writes a report to the job summary and can fail
the job when indicators are not met.

## How it fits into EVERSE

![How this action fits into the EVERSE research software quality ecosystem](docs/everse-architecture.svg)

- **Indicators:** the [EVERSE indicator catalogue](https://everse.software/indicators/website/indicators.html)
  defines what is checked, grouped into quality dimensions (FAIRness,
  maintainability, security, ...). Your repository lists the indicators it
  commits to in a configuration such as `.resqui.json`.
- **Engine:** [resqui](https://github.com/EVERSE-ResearchSoftware/QualityPipelines)
  checks each indicator and writes a JSON-LD assessment. This action installs
  it from [our fork](https://github.com/BiodataAnalysisGroup/QualityPipelines),
  which adds a pass/fail outcome per check and `fail-on`.
- **Tools:** resqui delegates each check to an existing tool (RSFC, OpenSSF
  Scorecard, HowFairIs, ...), most of them described in the EVERSE
  [TechRadar](https://github.com/EVERSE-ResearchSoftware/TechRadar).
- **This action** runs resqui from your repository's workflow on every push or
  pull request and reports the results.
- **DashVERSE:** the [EVERSE dashboard](https://github.com/EVERSE-ResearchSoftware/DashVERSE)
  collects assessments from many repositories. The action uploads to it when
  you give it a token; see [Uploading to DashVERSE](#uploading-to-dashverse).

The diagram's source is [`docs/everse-architecture.excalidraw`](docs/everse-architecture.excalidraw).

## Quick start

Add `.github/workflows/quality.yml` to your repository:

```yaml
name: Software quality

on:
  push:
  pull_request:

jobs:
  resqui:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: BiodataAnalysisGroup/eosc-arena-software-quality-action@v1
```

This checks the [default set of indicators](configurations/default.json) and
reports the results without failing the job. Open the workflow run to see the
report in its summary.

## What it does

1. Installs resqui (from `BiodataAnalysisGroup/QualityPipelines`, pinned by
   `resqui-version`) in an isolated virtual environment.
2. Runs the indicators listed in the configuration against the checked-out
   commit.
3. Adds a Markdown report to the job summary and uploads the JSON and Markdown
   reports as a workflow artifact.
4. Uploads the assessment to DashVERSE, if `dashverse-token` is set.
5. Fails the job if any check has an outcome listed in `fail-on`.

## Inputs

| Input | Default | Description |
|---|---|---|
| `config` | bundled [`default.json`](configurations/default.json) | Path to a resqui configuration file, relative to your repository root. |
| `fail-on` | *(empty)* | Comma-separated outcomes that fail the job: `fail`, `not_run`, or `fail,not_run`. Empty only reports. |
| `github-token` | `${{ github.token }}` | Token for plugins that query the GitHub API. The default is enough for public repositories. |
| `resqui-version` | a pinned release | Tag, branch or commit of `BiodataAnalysisGroup/QualityPipelines` to install. |
| `dashverse-token` | *(empty)* | DashVERSE API token, from a repository secret. When set, the assessment is uploaded to DashVERSE. See [Uploading to DashVERSE](#uploading-to-dashverse). |
| `dashverse-endpoint` | *(empty)* | DashVERSE API URL, e.g. `http://192.168.1.10:3000`. A `dashverse_url` in the configuration file takes precedence; with neither, the public instance `https://api.dashverse.cloud` is used. |
| `job-summary` | `true` | Add the Markdown report to the job summary. |
| `artifact-name` | `resqui-report` | Name of the uploaded report artifact. Empty disables the upload. Use distinct names if the action runs more than once in a workflow. |

## Outputs

| Output | Description |
|---|---|
| `passed` | Number of checks whose indicator is satisfied. |
| `failed` | Number of checks whose indicator is not satisfied. |
| `not-run` | Number of checks that could not be performed. |
| `uploaded` | DashVERSE upload result: `true`, `false` (a token was given but the upload failed, with a warning annotation) or `skipped` (no token). |
| `report-json` | Path to the JSON-LD report. |
| `report-markdown` | Path to the Markdown report. |

## Check outcomes and failing the job

Every check ends with one of three outcomes:

| Outcome | Meaning | Example |
|---|---|---|
| `pass` | The indicator is satisfied. | A `LICENSE` file was found. |
| `fail` | The indicator was checked and is not satisfied. | No dependencies are declared. |
| `not_run` | The check could not be performed. | A Docker-based plugin on a runner without Docker. |

By default the action only reports. To use it as a quality gate, set `fail-on`:

```yaml
      - uses: BiodataAnalysisGroup/eosc-arena-software-quality-action@v1
        with:
          config: .resqui.json
          fail-on: fail,not_run
```

Including `not_run` makes sure a check that silently stops working (for
example after a runner change) fails the job instead of being ignored. The
reports are always written and uploaded before the job fails, and an error
annotation summarises the counts.

The outputs can also drive your own logic:

```yaml
      - uses: BiodataAnalysisGroup/eosc-arena-software-quality-action@v1
        id: quality
      - if: steps.quality.outputs.failed != '0'
        run: echo "${{ steps.quality.outputs.failed }} indicators need attention"
```

## Configuration

A configuration lists the indicators to check and the resqui plugin that checks
each one:

```json
{
  "indicators": [
    { "name": "software_has_license", "plugin": "RSFC", "@id": "https://w3id.org/everse/i/indicators/software_has_license" },
    { "name": "software_has_tests", "plugin": "RSFC", "@id": "https://w3id.org/everse/i/indicators/software_has_tests" }
  ]
}
```

- `name` is the check performed by the plugin, `plugin` the resqui plugin
  class, and `@id` the indicator in the
  [EVERSE indicator catalogue](https://w3id.org/everse/i/indicators/).
- Run `resqui indicators` to list the plugins and the checks each provides.
- Start from the [default configuration](configurations/default.json) and keep
  the indicators your project commits to. For a quality gate, a smaller list
  you actually meet with `fail-on: fail,not_run` works better than the full
  list with failures you have decided to accept.

### Default indicators

| Indicator | Plugin | Looks at |
|---|---|---|
| `software_has_license` | RSFC | Commit |
| `software_has_citation` | RSFC | Commit |
| `software_has_documentation` | RSFC | Commit |
| `software_has_tests` | RSFC | Commit |
| `requirements_specified` | RSFC | Commit |
| `versioning_standards_use` | RSFC | Commit |
| `persistent_and_unique_identifier` | RSFC | Commit |
| `descriptive_metadata` | RSFC | Commit and repository metadata |
| `archived_in_software_heritage` | RSFC | Commit (Software Heritage badge) |
| `repository_workflows` | RSFC | Commit |
| `version_control_use` | RSFC | Repository |
| `has_releases` | RSFC | Repository (GitHub releases) |
| `has_ci_tests` | OpenSSF Scorecard | Repository (CI on merged pull requests) |
| `has_published_package` | OpenSSF Scorecard | Repository (publishing workflows on the default branch) |

"Commit" indicators assess the checked-out commit, so they reflect the branch
or pull request being tested. "Repository" indicators look at the repository on
GitHub as a whole: on a feature branch or pull request they still reflect the
default branch and the repository's history.

Some details of how the checks decide, observed in the [example](#example):

- `software_has_license` also accepts the license GitHub detects for the
  repository, which comes from the default branch. A branch without a
  `LICENSE` file can still pass when the default branch has one.
- `software_has_citation` accepts a `CITATION.cff` and also a "Citation"
  section in the README.
- `descriptive_metadata` needs a description, programming language, creation
  date and keywords. A `codemeta.json` provides all four.
- `persistent_and_unique_identifier` looks for an identifier such as a DOI,
  which you typically get by archiving a release (for example on Zenodo).

## Example

[`thodkatz/everse-resqui-demo`](https://github.com/thodkatz/everse-resqui-demo/tree/example/quality-action)
contains a small growth-curve fitting package whose history shows the action
at work, one commit per step. These runs used action `v1.0.0` (resqui
`v0.2.0+biodata.2`); later releases can decide some checks differently.

| Step | Commit | Configuration | Result |
|---|---|---|---|
| 1. A research script with typical gaps: no license file, citation, dependency list, version or tests | [`374465e`](https://github.com/thodkatz/everse-resqui-demo/commit/374465e) | default, report only | [4 passed, 10 failed](https://github.com/thodkatz/everse-resqui-demo/actions/runs/37674810693) |
| 2. Packaged with `pyproject.toml`, tests, a test workflow, `LICENSE`, `CITATION.cff` and a README | [`e3e3326`](https://github.com/thodkatz/everse-resqui-demo/commit/e3e3326) | default, report only | [8 passed, 6 failed](https://github.com/thodkatz/everse-resqui-demo/actions/runs/37675169067) |
| 3. Adds `codemeta.json` and enforces the nine indicators it meets (`.resqui.json`, `fail-on: fail,not_run`) | [`e57a9ab`](https://github.com/thodkatz/everse-resqui-demo/commit/e57a9ab) | `.resqui.json`, gate | [9/9 passed](https://github.com/thodkatz/everse-resqui-demo/actions/runs/37677917948) |
| Regression: the tests and `CITATION.cff` are deleted ([branch](https://github.com/thodkatz/everse-resqui-demo/tree/example/quality-action-regression)) | [`743ac7a`](https://github.com/thodkatz/everse-resqui-demo/commit/743ac7a) | `.resqui.json`, gate | [job fails: `software_has_tests`](https://github.com/thodkatz/everse-resqui-demo/actions/runs/37678149006) |

The indicators still failing after step 2 are the ones a code change alone
cannot fix: GitHub releases, a Software Heritage archive, a DOI, and OpenSSF
Scorecard's repository-level checks. Step 3 leaves them out of the gate. In
the regression, the citation check keeps passing because the README still has
a "Citation" section.

## Uploading to DashVERSE

Set `dashverse-token` to upload each assessment to a
[DashVERSE](https://github.com/EVERSE-ResearchSoftware/DashVERSE) instance,
where it appears on the project's dashboards:

```yaml
      - uses: BiodataAnalysisGroup/eosc-arena-software-quality-action@v1
        with:
          dashverse-token: ${{ secrets.DASHVERSE_TOKEN }}
          dashverse-endpoint: ${{ vars.DASHVERSE_ENDPOINT }}
```

- **Token:** create it in the DashVERSE portal (or via its backend API). It
  belongs to one project and expires after at most 90 days, so rotate the
  secret.
- **Endpoint:** the instance's PostgREST URL (port 3000 on a default
  deployment). A `dashverse_url` in the configuration file takes precedence
  over this input. If the input is empty (for example an undefined repository
  variable), the upload goes to the public instance. The runner must be able to
  reach the endpoint: an instance on a private network needs a self-hosted
  runner inside that network.
- **Self-hosted runners and public repositories:** don't trigger such a
  workflow on `pull_request` (code from forks would run on your runner) or
  `pull_request_target` (it would also get the token). Use `push` or
  `workflow_dispatch`.
- **A failed upload does not fail the job.** It raises a warning annotation
  and sets the `uploaded` output to `false`; check the output if the upload
  must succeed.

## Runner requirements

- **Python** is set up by the action.
- **Docker** is needed by the RSFC and OpenSSF Scorecard plugins. GitHub-hosted
  Ubuntu runners have it. On self-hosted runners, install Docker or those checks
  end up `not_run`.
- **Network access** to GitHub, Docker Hub and GHCR, and to `everse.software`
  for the indicator vocabulary (optional: without it resqui skips the `@id`
  check).

The first run on a runner pulls the plugin images, which takes a few minutes.

## Reports

- **Job summary:** a table with each indicator, the tool that checked it, its
  outcome and the evidence.
- **Artifact** (`resqui-report` by default): `resqui_summary.json`, a JSON-LD
  assessment following the EVERSE RSQA schema with an `outcome` per check, and
  `resqui_summary.md`.

## Versioning

Pin a release tag (`@v1`) rather than `@main`. Each action release pins a
tested resqui version; set `resqui-version` to try another one. A release that
changes the pinned resqui version or the default configuration is a minor
release, since results can change.

### Release notes

**v1.2.0**: upload to DashVERSE, resqui `v0.3.0+biodata.3`.

- resqui uploads only the fields DashVERSE can store: resqui 0.3.0 added
  top-level `name` and `description`, which DashVERSE rejected.
- New inputs `dashverse-token` and `dashverse-endpoint`, and a new output
  `uploaded`. See [Uploading to DashVERSE](#uploading-to-dashverse). Without a
  token nothing changes.

**v1.1.0**: resqui `v0.3.0+biodata.2`, based on upstream resqui `v0.3.0`.

- **Renamed checks.** resqui `v0.3.0` renamed some checks to their indicator
  names. The old names still work and print a warning; update your
  configuration when convenient:

  | Plugin | Old name | New name |
  |---|---|---|
  | CFFConvert | `has_citation` | `software_has_citation` |
  | Gitleaks | `has_no_security_leak` | `no_leaked_credentials` |
  | HowFairIs | `has_license` | `software_has_license` |
  | OEBFAIR | `has_documentation` | `software_has_documentation` |
  | OEBFAIR | `has_license` | `software_has_license` |
  | OEBFAIR | `has_package` | `has_published_package` |
  | OEBFAIR | `unique_identifier` | `persistent_and_unique_identifier` |
- **Results can change.** The plugins are newer (e.g. OpenSSF Scorecard
  `v5.6.0`, whose `has_no_binary_artifacts` now reads the Binary-Artifacts
  check), and resqui warns about indicator `@id`s that are not in the EVERSE
  vocabulary, which it downloads from `everse.software` (if that fails, the
  check is skipped).
- The default configuration's `has_ci_tests` `@id` is now
  `.../indicators/has_ci_tests` (it was `has_ci-tests`, which is not in the
  vocabulary).
- A plugin whose tool is missing (e.g. no Docker on the runner) is reported as
  `not_run` instead of crashing resqui.

**v1.0.0**: first release, resqui `v0.2.0+biodata.2`.
