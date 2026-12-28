# shellcheck shell=bash
#
# T3 Code: turn off product telemetry.
#
# The desktop app reads this variable from a login shell when it starts, and
# locks its telemetry setting to the value. Servers and the `t3` command read
# it from their environment.
export T3CODE_TELEMETRY_TIER=off
