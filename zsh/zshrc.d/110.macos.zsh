# shellcheck shell=zsh
# ------------------------------------------------------------------------------
# macOS-Specific Environment Configuration
#
# This file should only run on macOS. It sets environment variables
# for development tools commonly installed via Homebrew.
# ------------------------------------------------------------------------------
if [[ "$PLATFORM" == "mac" ]]; then

    # Set environment variables for Homebrew-installed packages if brew is available.
    # Single brew --prefix call instead of three (~50-200ms each).
    if type brew &>/dev/null; then
        _brew_prefix="$(brew --prefix)"
        # These are optional dependencies. Preserve explicit machine-local
        # settings and do not advertise paths for packages that are absent.
        if [[ -z "${OPENBLAS:-}" && -d "${_brew_prefix}/opt/openblas" ]]; then
            export OPENBLAS="${_brew_prefix}/opt/openblas"
        fi
        if [[ -z "${HDF5_DIR:-}" && -d "${_brew_prefix}/opt/hdf5" ]]; then
            export HDF5_DIR="${_brew_prefix}/opt/hdf5"
        fi
        if [[ -z "${LLVM_CONFIG:-}" && -x "${_brew_prefix}/opt/llvm/bin/llvm-config" ]]; then
            export LLVM_CONFIG="${_brew_prefix}/opt/llvm/bin/llvm-config"
        fi
        unset -v _brew_prefix
    fi

    # Keep one alignment flag while preserving the order of caller flags.
    _macos_cflags=(${=CFLAGS})
    _macos_cflags=(${_macos_cflags:#-falign-functions=8})
    _macos_cflags=(-falign-functions=8 "${_macos_cflags[@]}")
    export CFLAGS="${(j: :)_macos_cflags}"
    unset _macos_cflags

fi
