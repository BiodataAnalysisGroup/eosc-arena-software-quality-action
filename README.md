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

This checks the [default set of indicators](#default-indicators) (resqui's
[`eosc-arena` profile](https://github.com/BiodataAnalysisGroup/QualityPipelines/blob/main/configurations/eosc-arena/readme.md)) and
reports the results without failing the job. Open the workflow run to see the
report in its summary.

## What it does

1. Installs resqui (from `BiodataAnalysisGroup/QualityPipelines`, pinned by
   `resqui-version`) in an isolated virtual environment.
2. Installs the tools the configuration needs (RSFC, OpenSSF Scorecard,
   Gitleaks) at the versions resqui pins, with `resqui install-tools`. With
   `tool-mode: docker` it uses their Docker images instead.
3. Runs the indicators listed in the configuration against the checked-out
   commit.
4. Adds a Markdown report to the job summary and uploads the JSON and Markdown
   reports as a workflow artifact.
5. Uploads the assessment to DashVERSE, if `dashverse-token` is set.
6. Fails the job if any check has an outcome listed in `fail-on`.

## Inputs

| Input | Default | Description |
|---|---|---|
| `config` | *(empty)* | Path to a resqui configuration file, relative to your repository root. When set, it is used instead of `config-name`. |
| `config-name` | `eosc-arena` | A configuration bundled with resqui: `eosc-arena` (CI-neutral, the default) or `eosc-arena-github` (adds the checks that need GitHub Actions evidence). See [Default indicators](#default-indicators). |
| `tool-mode` | `native` | How RSFC, OpenSSF Scorecard and Gitleaks run: `native` (installed on the runner, no Docker needed) or `docker` (their Docker images). See [Runner requirements](#runner-requirements). |
| `fail-on` | *(empty)* | Comma-separated outcomes that fail the job: `fail`, `not_run`, or `fail,not_run`. Empty only reports. |
| `github-token` | `${{ github.token }}` | Token for plugins that query the GitHub API. The default is enough for public repositories. |
| `resqui-version` | a pinned release | Tag, branch or commit of `BiodataAnalysisGroup/QualityPipelines` to install. The defaults of `config-name` and `tool-mode` need `v0.3.0+biodata.4` or later; for an older release set `config` (a path) and `tool-mode: docker`. |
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
| `not_run` | The check could not be performed. | A tool that could not be installed or started. |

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
- Start from the default configuration (`resqui -C detail eosc-arena` lists it;
  the file is [`eosc-arena.json`](https://github.com/BiodataAnalysisGroup/QualityPipelines/blob/main/configurations/eosc-arena/eosc-arena.json))
  and keep the indicators your project commits to. For a quality gate, a smaller list
  you actually meet with `fail-on: fail,not_run` works better than the full
  list with failures you have decided to accept.

### Default indicators

The default is resqui's [`eosc-arena` profile](https://github.com/BiodataAnalysisGroup/QualityPipelines/blob/main/configurations/eosc-arena/readme.md): 20 checks that can be
met whatever CI system builds the software. It is based on the EVERSE
"prototype tools" tier.

| Indicator | Tool | Looks at |
|---|---|---|
| `software_has_license` | RSFC | Commit |
| `software_has_documentation` | RSFC | Commit |
| `requirements_specified` | RSFC | Commit |
| `versioning_standards_use` | RSFC | Commit |
| `software_has_tests` | RSFC | Commit |
| `software_is_containerized` | RSFC | Commit (a Dockerfile or similar) |
| `has_contribution_guidelines` | RSFC | Commit |
| `archived_in_software_heritage` | RSFC | Commit (Software Heritage badge) |
| `persistent_and_unique_identifier` | RSFC | Commit |
| `software_has_citation` | RSFC | Commit |
| `descriptive_metadata` | RSFC | Commit and repository metadata |
| `archived_in_scholarly_repository` | RSFC | Commit (Zenodo badge) |
| `codemeta_completeness` | RSFC | Commit (`codemeta.json`) |
| `has_active_contributors` | RSFC | Commit (contributors in `codemeta.json`, `pyproject.toml`, …) |
| `version_control_use` | RSFC | Repository |
| `has_releases` | RSFC | Repository (GitHub releases) |
| `support_issue_tracking` | RSFC | Repository |
| `no_critical_vulnerability` | OpenSSF Scorecard | Repository |
| `has_no_binary_artifacts` | OpenSSF Scorecard | Repository |
| `no_leaked_credentials` | Gitleaks | Repository (full git history) |

**Private repositories:** Gitleaks clones the repository itself, without the
credentials `actions/checkout` uses, so on a private repository
`no_leaked_credentials` ends up `not_run`. Use a configuration without it
(`config`), or leave `not_run` out of `fail-on`.

`config-name: eosc-arena-github` adds five checks that only recognise evidence
produced by GitHub Actions (or GitLab CI): `repository_workflows` (RSFC) and
`has_ci_tests`, `has_published_package`, `static_analysis_common_vulnerabilities`
and `uses_tool_for_warnings_and_mistakes` (OpenSSF Scorecard). Software built
and tested by another CI fails these even when it follows the practice.

Three OpenSSF Scorecard checks are left out of both profiles pending a
decision, since they may not fit published software such as models in a
catalogue: `project_is_active` (a finished, stable project has no recent
activity), `human_code_review_requirement` (needs reviewed pull requests on
GitHub) and `dependency_management` (Dependabot or Renovate configuration).
Add them to your own `config` to use them.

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

- **Python** and **uv** are set up by the action. With the default
  `tool-mode: native`, `resqui install-tools` installs the tools on each run:
  RSFC with uv in its own Python 3.12 environment (about 1.3 GB, mostly
  libraries RSFC pulls in), and the OpenSSF Scorecard and Gitleaks release
  binaries, checked against their published checksums. **No Docker needed**,
  which suits self-hosted runners that run in containers.
- **Docker** is needed only with `tool-mode: docker`. GitHub-hosted Ubuntu
  runners have it. Without it, those checks end up `not_run`. The first run on
  a runner pulls the images (RSFC's is about 2.5 GB).
- **Network access** to GitHub, PyPI and uv's Python downloads (native mode)
  or Docker Hub and GHCR (Docker mode), and to `everse.software` for the
  indicator vocabulary (optional: without it resqui skips the `@id` check).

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

**v1.4.0**: default profile without three Scorecard checks, resqui `v0.3.0+biodata.5`.

- **The default configuration has 20 checks** (was 23): resqui's
  `eosc-arena` profile leaves out `project_is_active`,
  `human_code_review_requirement` and `dependency_management` pending a
  decision (see [Default indicators](#default-indicators)).
  `eosc-arena-github` drops them too (25 checks). Results change only by
  those three checks.

**v1.3.0**: a CI-neutral default, native tools, resqui `v0.3.0+biodata.4`.

- **The default configuration changed** to resqui's [`eosc-arena` profile](https://github.com/BiodataAnalysisGroup/QualityPipelines/blob/main/configurations/eosc-arena/readme.md)
  (23 checks), which can be met whatever CI builds the software. Results change:
  - Removed: `repository_workflows`, `has_ci_tests` and `has_published_package`,
    which only recognise GitHub Actions (or GitLab CI) evidence. Get them back
    with `config-name: eosc-arena-github`.
  - Added: `software_is_containerized`, `has_contribution_guidelines`,
    `support_issue_tracking`, `archived_in_scholarly_repository`,
    `codemeta_completeness`, `has_active_contributors` (RSFC);
    `no_critical_vulnerability`, `has_no_binary_artifacts`,
    `project_is_active`, `dependency_management`,
    `human_code_review_requirement` (OpenSSF Scorecard);
    `no_leaked_credentials` (Gitleaks).
  - The action's own `configurations/default.json` is gone. New input
    `config-name` selects a configuration bundled with resqui.
- **Native tools by default.** RSFC, OpenSSF Scorecard and Gitleaks are
  installed on the runner by `resqui install-tools` and run without Docker.
  New input `tool-mode: docker` keeps the Docker images. Both modes gave
  identical results in our tests, and native was faster on GitHub-hosted
  runners (61 s against 105 s for the default configuration, install
  included). A tool that fails to install gives a warning, and its checks
  are `not_run`.
- **Private repositories:** the new default includes Gitleaks'
  `no_leaked_credentials`, which is `not_run` on a private repository (see
  [Default indicators](#default-indicators)).
- **Older resqui releases:** with `resqui-version` older than
  `v0.3.0+biodata.4`, set `config` and `tool-mode: docker`.
- **RSFC `0.2.3`** (was `0.2.0`).
- **Security fix:** when OpenSSF Scorecard failed in Docker mode, its error
  message, and with it the report, could contain the GitHub token. The token
  now goes through the environment.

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
