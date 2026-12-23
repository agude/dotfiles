# shellcheck shell=bash
#
# 1Password CLI (`op`): always use the desktop app.
#
# `op` reads a settings file in the app's group container to learn that
# "Integrate with 1Password CLI" is on. macOS 27 can block a terminal from that
# file even when its "Data shared by 1Password" switch is on, and `op` then
# reports "No accounts configured". This variable makes `op` contact the app
# without the file. The app still authorizes access.
if [[ "$PLATFORM" == "mac" ]]; then
    export OP_BIOMETRIC_UNLOCK_ENABLED=true
fi
