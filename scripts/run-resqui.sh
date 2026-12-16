#!/usr/bin/env bash
# Runs resqui and exposes its results as step outputs.
#
# This step never fails on its own: the job summary and artifact steps must
# still run, so the exit code is passed on and check-result.sh decides.
#
# Inputs (environment): RESQUI_BIN, RESQUI_CONFIG (a path; empty uses
# RESQUI_CONFIG_NAME, a configuration bundled with resqui), RESQUI_TOOL_MODE,
# RESQUI_TOOLS_ENV, RESQUI_GITHUB_TOKEN, RESQUI_FAIL_ON, RESQUI_OUTPUT_DIR,
# RESQUI_DASHVERSE_TOKEN, RESQUI_DASHVERSE_ENDPOINT, GITHUB_OUTPUT.
set -uo pipefail

mkdir -p "$RESQUI_OUTPUT_DIR"
json="$RESQUI_OUTPUT_DIR/resqui_summary.json"
md="$RESQUI_OUTPUT_DIR/resqui_summary.md"
# The console log stays out of the report directory, which is uploaded as an artifact.
log="$(mktemp)"
trap 'rm -f "$log"' EXIT

# shellcheck source=SCRIPTDIR/config-args.sh
source "$(dirname "$0")/config-args.sh"
args=("${config_args[@]}" -o "$json" --md "$md")
if [[ -n "${RESQUI_GITHUB_TOKEN:-}" ]]; then
  args+=(-t "$RESQUI_GITHUB_TOKEN")
fi
if [[ -n "${RESQUI_FAIL_ON:-}" ]]; then
  args+=(--fail-on "$RESQUI_FAIL_ON")
fi
# Tools: in native mode, the RESQUI_<TOOL>_BIN variables written by
# install-tools.sh; in Docker mode none, even if the job's environment sets
# them. Only the action's inputs decide.
tool_vars=(RESQUI_RSFC_BIN RESQUI_SCORECARD_BIN RESQUI_GITLEAKS_BIN)
unset "${tool_vars[@]}"
if [[ "${RESQUI_TOOL_MODE:-docker}" == native ]]; then
  if [[ -f "${RESQUI_TOOLS_ENV:-}" ]]; then
    # shellcheck disable=SC1090
    source "$RESQUI_TOOLS_ENV"
  fi
  # A tool that wasn't installed must not fall back to Docker: resqui
  # reports its checks as not_run ("<VAR>=not-installed: command not found").
  for var in "${tool_vars[@]}"; do
    if [[ -z "${!var:-}" ]]; then
      export "$var=not-installed"
    fi
  done
fi

# DashVERSE: passed through the environment, which keeps the token off the
# command line. Only the action's inputs decide, not the job's environment.
# DASHVERSE_URL is read by resqui >= 0.3.0, DASHVERSE_ENDPOINT by the older
# v0.2.0+biodata.* releases; setting both keeps an older resqui-version from
# silently sending a private instance's token to the public one.
unset DASHVERSE_TOKEN DASHVERSE_URL DASHVERSE_ENDPOINT
if [[ -n "${RESQUI_DASHVERSE_TOKEN:-}" ]]; then
  export DASHVERSE_TOKEN="$RESQUI_DASHVERSE_TOKEN"
fi
if [[ -n "${RESQUI_DASHVERSE_ENDPOINT:-}" ]]; then
  export DASHVERSE_URL="$RESQUI_DASHVERSE_ENDPOINT" DASHVERSE_ENDPOINT="$RESQUI_DASHVERSE_ENDPOINT"
fi

"$RESQUI_BIN" "${args[@]}" | tee "$log"
code=${PIPESTATUS[0]}
echo "exit-code=$code" >> "$GITHUB_OUTPUT"

# resqui reports the upload on one line ("Publishing summary ✔" or
# "✖ <error>") and exits 0 even when it fails, so read that line. With a token,
# anything but ✔ (including no line at all, e.g. resqui stopped earlier) is a
# failed upload.
if [[ -z "${RESQUI_DASHVERSE_TOKEN:-}" ]]; then
  echo "uploaded=skipped" >> "$GITHUB_OUTPUT"
else
  esc=$'\e'
  line="$(sed "s/${esc}\[[0-9;]*m//g" "$log" | grep '^Publishing summary' | tail -1)"
  publish="${line#Publishing summary }"
  if [[ "$publish" == ✔* ]]; then
    echo "uploaded=true" >> "$GITHUB_OUTPUT"
  else
    echo "uploaded=false" >> "$GITHUB_OUTPUT"
    if [[ -z "$line" ]]; then
      reason="resqui did not reach the upload (exit code $code)"
    elif [[ "$publish" == ✖* ]]; then
      reason="${publish#✖ }"
    else
      reason="resqui stopped during the upload (exit code $code)"
    fi
    # Escape for a workflow command (the reason is one line): % first, then CR.
    reason="${reason//'%'/%25}"; reason="${reason//$'\r'/%0D}"
    # resqui may have stopped mid-line; a workflow command must start a line.
    if [[ -s "$log" && -n "$(tail -c1 "$log")" ]]; then
      echo
    fi
    echo "::warning title=DashVERSE upload::The assessment was not uploaded: $reason"
  fi
fi

if [[ -f "$json" ]]; then
  echo "report-json=$json" >> "$GITHUB_OUTPUT"
  python3 - "$json" >> "$GITHUB_OUTPUT" <<'EOF'
import json
import sys

checks = json.load(open(sys.argv[1])).get("checks", [])
outcomes = [check.get("outcome") for check in checks]
print(f"passed={outcomes.count('pass')}")
print(f"failed={outcomes.count('fail')}")
print(f"not-run={outcomes.count('not_run')}")
EOF
fi
if [[ -f "$md" ]]; then
  echo "report-markdown=$md" >> "$GITHUB_OUTPUT"
fi
exit 0
