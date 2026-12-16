#!/usr/bin/env bash
# Installs the tools the configuration needs for native mode (RSFC, OpenSSF
# Scorecard, Gitleaks) with `resqui install-tools`, at the versions resqui
# pins, and writes its `export RESQUI_<TOOL>_BIN=...` lines to a file that
# run-resqui.sh sources. The variables don't go to $GITHUB_ENV, so they don't
# leak into the job's later steps.
#
# A tool that fails to install doesn't fail the step: the others are still
# exported, and run-resqui.sh reports that tool's checks as not_run, so the
# report is still written and fail-on decides.
#
# Inputs (environment): RESQUI_BIN, RESQUI_CONFIG, RESQUI_CONFIG_NAME,
# RESQUI_TOOLS_PREFIX, RESQUI_TOOLS_ENV.
set -uo pipefail

# shellcheck source=SCRIPTDIR/config-args.sh
source "$(dirname "$0")/config-args.sh"

"$RESQUI_BIN" install-tools "${config_args[@]}" --prefix "$RESQUI_TOOLS_PREFIX" > "$RESQUI_TOOLS_ENV"
code=$?
echo "Native tools:"
sed 's/^export /  /' "$RESQUI_TOOLS_ENV"
if [[ $code -ne 0 ]]; then
  echo "::warning title=Native tools::resqui install-tools failed (exit code $code); the checks of tools that did not install are reported as not_run. See the 'Install native tools' step log."
fi
exit 0
