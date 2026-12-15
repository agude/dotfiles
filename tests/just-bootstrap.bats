#!/usr/bin/env bats
# Exercise the real `just bootstrap` recipe against a stub installer and the
# real plugin bootstrap script with stub curl and nvim.

setup() {
    command -v just >/dev/null || skip "just is required"
    REPOSITORY_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    TEST_ROOT="$(mktemp -d "${BATS_TEST_TMPDIR}/just-bootstrap.XXXXXX")"
    FIXTURE="${TEST_ROOT}/dotfiles"
    TEST_HOME="${TEST_ROOT}/home"
    TEST_BIN="${TEST_ROOT}/stubs"
    CALLS="${TEST_ROOT}/calls"
    mkdir -p "${FIXTURE}/bin" "$TEST_HOME" "$TEST_BIN" "$CALLS"
    cp "${REPOSITORY_ROOT}/justfile" "${FIXTURE}/justfile"
    cp "${REPOSITORY_ROOT}/bin/bootstrap-vim-plugins.sh" "${FIXTURE}/bin/"

    cat > "${FIXTURE}/install.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${CALLS}/install"
EOF
    cat > "${TEST_BIN}/curl" <<'EOF'
#!/usr/bin/env bash
output=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --output) output="$2"; shift 2 ;;
        *) shift ;;
    esac
done
printf 'vim-plug fixture\n' > "$output"
printf 'curl\n' >> "${CALLS}/curl"
EOF
    cat > "${TEST_BIN}/nvim" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${CALLS}/nvim"
EOF
    chmod +x "${FIXTURE}/install.sh" "${TEST_BIN}/curl" "${TEST_BIN}/nvim"
}

teardown() {
    rm -rf "$TEST_ROOT"
}

run_bootstrap() {
    run env CALLS="$CALLS" HOME="$TEST_HOME" PATH="${TEST_BIN}:${PATH}" \
        just --justfile "${FIXTURE}/justfile" --working-directory "$FIXTURE" \
        bootstrap "$@"
}

assert_inspection_only() {
    local flag="$1"
    run_bootstrap "$flag"

    [[ "$status" -eq 0 ]] || false
    [[ "$(cat "${CALLS}/install")" == "$flag" ]] || false
    [[ ! -e "${CALLS}/curl" ]] || false
    [[ ! -e "${CALLS}/nvim" ]] || false
    run find "$TEST_HOME" -mindepth 1
    [[ -z "$output" ]] || false
}

@test "bootstrap --dry-run does not synchronize plugins" {
    assert_inspection_only --dry-run
}

@test "bootstrap --show does not synchronize plugins" {
    assert_inspection_only --show
}

@test "bootstrap --help does not synchronize plugins" {
    assert_inspection_only --help
}

@test "bootstrap -h does not synchronize plugins" {
    assert_inspection_only -h
}

@test "bootstrap installs and synchronizes plugins once" {
    run_bootstrap --profile work

    [[ "$status" -eq 0 ]] || false
    [[ "$(cat "${CALLS}/install")" == "--profile work" ]] || false
    [[ "$(wc -l < "${CALLS}/curl" | tr -d ' ')" == "1" ]] || false
    [[ "$(wc -l < "${CALLS}/nvim" | tr -d ' ')" == "1" ]] || false
    [[ "$(cat "${CALLS}/nvim")" == *"+PlugInstall --sync"* ]] || false
}

@test "bootstrap without arguments installs and synchronizes plugins" {
    run_bootstrap

    [[ "$status" -eq 0 ]] || false
    [[ "$(wc -l < "${CALLS}/install" | tr -d ' ')" == "1" ]] || false
    [[ "$(wc -l < "${CALLS}/nvim" | tr -d ' ')" == "1" ]] || false
}
