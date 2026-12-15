#!/usr/bin/env bats

setup() {
    MACOS_SCRIPT="${BATS_TEST_DIRNAME}/../zsh/zshrc.d/110.macos.zsh"
    TEST_ROOT="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_ROOT"
}

@test "macOS compiler flags remain unique after reload" {
    run env PATH=/usr/bin:/bin PLATFORM=mac CFLAGS='-O2 -g' zsh -f -c '
        source "$1"
        source "$1"
        print -r -- "$CFLAGS"
    ' _ "$MACOS_SCRIPT"

    [[ "$status" -eq 0 ]] || false
    [[ "$output" == "-falign-functions=8 -O2 -g" ]] || false
}

@test "macOS compiler flags collapse existing duplicates" {
    run env PATH=/usr/bin:/bin PLATFORM=mac \
        CFLAGS='-O2 -falign-functions=8 -g -falign-functions=8' \
        zsh -f -c 'source "$1"; print -r -- "$CFLAGS"' _ "$MACOS_SCRIPT"

    [[ "$status" -eq 0 ]] || false
    [[ "$output" == "-falign-functions=8 -O2 -g" ]] || false
}

@test "non-macOS compiler flags remain unchanged" {
    run env PATH=/usr/bin:/bin PLATFORM=linux CFLAGS='-O2 -g' \
        zsh -f -c 'source "$1"; print -r -- "$CFLAGS"' _ "$MACOS_SCRIPT"

    [[ "$status" -eq 0 ]] || false
    [[ "$output" == "-O2 -g" ]] || false
}

@test "Homebrew without optional libraries does not export nonexistent paths" {
    run env -u OPENBLAS -u HDF5_DIR -u LLVM_CONFIG \
        PLATFORM=mac BREW_PREFIX="$TEST_ROOT" zsh -f -c '
        set -e
        brew() { print -r -- "$BREW_PREFIX"; }
        source "$1"
        [[ -z "${OPENBLAS-}${HDF5_DIR-}${LLVM_CONFIG-}" ]] || false
    ' _ "$MACOS_SCRIPT"

    [[ "$status" -eq 0 ]] || false
}

@test "installed Homebrew libraries fill only unset environment overrides" {
    mkdir -p "$TEST_ROOT/opt/openblas" "$TEST_ROOT/opt/hdf5" "$TEST_ROOT/opt/llvm/bin"
    touch "$TEST_ROOT/opt/llvm/bin/llvm-config"
    chmod +x "$TEST_ROOT/opt/llvm/bin/llvm-config"
    run env -u HDF5_DIR -u LLVM_CONFIG OPENBLAS=/custom/openblas \
        PLATFORM=mac BREW_PREFIX="$TEST_ROOT" zsh -f -c '
        set -e
        brew() { print -r -- "$BREW_PREFIX"; }
        source "$1"
        [[ "$OPENBLAS" == /custom/openblas ]] || false
        [[ "$HDF5_DIR" == "$BREW_PREFIX/opt/hdf5" ]] || false
        [[ "$LLVM_CONFIG" == "$BREW_PREFIX/opt/llvm/bin/llvm-config" ]] || false
    ' _ "$MACOS_SCRIPT"

    [[ "$status" -eq 0 ]] || false
}

@test "Bash startup profiler produces a complete log with native utilities" {
    mkdir -p "$TEST_ROOT/home" "$TEST_ROOT/tmp"
    printf 'echo startup-marker\n' > "$TEST_ROOT/home/.bashrc"
    run env HOME="$TEST_ROOT/home" TMPDIR="$TEST_ROOT/tmp" \
        bash --noprofile --norc -c 'source "$1"; test -s "$BASHTRACELOG"; cat "$BASHTRACELOG"' \
        _ "${BATS_TEST_DIRNAME}/../bash/bashrc.profiler"

    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"startup-marker"* ]] || false
    [[ "$output" == *"+ echo startup-marker"* ]] || false
    [[ "$output" == *"+ set +x"* ]] || false
    [[ "$output" != *"not a child"* ]] || false
    [[ "$output" != *"illegal option"* ]] || false
}

@test "Bash startup profiler still loads the shell when Python is unavailable" {
    mkdir -p "$TEST_ROOT/home" "$TEST_ROOT/bin"
    printf 'echo startup-marker\n' > "$TEST_ROOT/home/.bashrc"
    run env HOME="$TEST_ROOT/home" PATH="$TEST_ROOT/bin" \
        /bin/bash --noprofile --norc -c 'source "$1"' \
        _ "${BATS_TEST_DIRNAME}/../bash/bashrc.profiler"

    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"requires python3"* ]] || false
    [[ "$output" == *"startup-marker"* ]] || false
}

@test "Bash startup profiler completes while a startup background process is alive" {
    run python3 - "${BATS_TEST_DIRNAME}/../bash/bashrc.profiler" "$TEST_ROOT" <<'PYTEST'
import os
from pathlib import Path
import signal
import subprocess
import sys

profiler, root = sys.argv[1], Path(sys.argv[2])
home = root / "isolated home"
home.mkdir()
(home / ".bashrc").write_text("sleep 30 &\n_test_background_pid=$!\necho startup-marker\n")
env = dict(os.environ, HOME=str(home), TMPDIR=str(root))
process = subprocess.Popen(
    ["/bin/bash", "--noprofile", "--norc", "-e", "-c",
     'source "$1"; kill -0 "$_test_background_pid"; '
     'test -s "$BASHTRACELOG"; grep -F -- "+ set +x" "$BASHTRACELOG"; '
     'kill "$_test_background_pid"', "_", profiler],
    env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    text=True, start_new_session=True,
)
try:
    stdout, stderr = process.communicate(timeout=5)
    assert process.returncode == 0, stdout + stderr
    assert "startup-marker" in stdout, stdout
    print("Profiler completed with a live background process and a flushed log")
finally:
    # Only this test's process group; never leave the sleep or reader behind.
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    process.communicate()
PYTEST

    [[ "$status" -eq 0 ]] || false
}
