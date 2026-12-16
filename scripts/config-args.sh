# shellcheck shell=bash disable=SC2034  # config_args is used by the scripts that source this
# Sourced by install-tools.sh and run-resqui.sh, so both select the same
# configuration: RESQUI_CONFIG (a path) wins over RESQUI_CONFIG_NAME (a
# configuration bundled with resqui).
if [[ -n "${RESQUI_CONFIG:-}" ]]; then
  config_args=(-c "$RESQUI_CONFIG")
else
  config_args=(-C "$RESQUI_CONFIG_NAME")
fi
