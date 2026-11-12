#!/usr/bin/env bash
# Runs resqui and exposes its results as step outputs.
#
# This step never fails on its own: the job summary and artifact steps must
# still run, so the exit code is passed on and check-result.sh decides.
#
# Inputs (environment): RESQUI_BIN, RESQUI_CONFIG, RESQUI_GITHUB_TOKEN,
# RESQUI_FAIL_ON, RESQUI_OUTPUT_DIR, RESQUI_DASHVERSE_TOKEN,
# RESQUI_DASHVERSE_ENDPOINT, GITHUB_OUTPUT.
set -uo pipefail

mkdir -p "$RESQUI_OUTPUT_DIR"
json="$RESQUI_OUTPUT_DIR/resqui_summary.json"
md="$RESQUI_OUTPUT_DIR/resqui_summary.md"
log="$RESQUI_OUTPUT_DIR/resqui.log"

args=(-c "$RESQUI_CONFIG" -o "$json" --md "$md")
if [[ -n "${RESQUI_GITHUB_TOKEN:-}" ]]; then
  args+=(-t "$RESQUI_GITHUB_TOKEN")
fi
if [[ -n "${RESQUI_FAIL_ON:-}" ]]; then
  args+=(--fail-on "$RESQUI_FAIL_ON")
fi
if [[ -n "${RESQUI_DASHVERSE_TOKEN:-}" ]]; then
  args+=(-d "$RESQUI_DASHVERSE_TOKEN")
fi
if [[ -n "${RESQUI_DASHVERSE_ENDPOINT:-}" ]]; then
  args+=(-e "$RESQUI_DASHVERSE_ENDPOINT")
fi

"$RESQUI_BIN" "${args[@]}" | tee "$log"
code=${PIPESTATUS[0]}
echo "exit-code=$code" >> "$GITHUB_OUTPUT"

# resqui reports the upload on one line and exits 0 even when it fails,
# so read the line: "Publishing summary ✔", "✖ <error>" or "skipped ...".
publish="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | grep '^Publishing summary ' | tail -1)"
publish="${publish#Publishing summary }"
case "$publish" in
  ✔*) echo "uploaded=true" >> "$GITHUB_OUTPUT" ;;
  ✖*)
    echo "uploaded=false" >> "$GITHUB_OUTPUT"
    echo "::warning title=DashVERSE upload::The assessment was not uploaded: ${publish#✖ }"
    ;;
  *) echo "uploaded=skipped" >> "$GITHUB_OUTPUT" ;;
esac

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
