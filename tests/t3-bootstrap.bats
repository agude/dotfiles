#!/usr/bin/env bats

setup() {
    # The script passes physical paths, and /var is a link on macOS.
    TEST_ROOT="$(cd "$(mktemp -d "${BATS_TEST_TMPDIR}/t3-bootstrap.XXXXXX")" && pwd -P)"
    TEST_BIN="${TEST_ROOT}/bin"
    TEST_HOME="${TEST_ROOT}/home"
    CALLS="${TEST_ROOT}/calls"
    BOOTSTRAP_SCRIPT="${BATS_TEST_DIRNAME}/../bin/bootstrap-t3-projects.sh"
    FIXTURE="${TEST_ROOT}/dotfiles"
    mkdir -p "$TEST_BIN" "$CALLS" "${FIXTURE}/bin" "${FIXTURE}/llm/t3" \
        "${TEST_HOME}/first" "${TEST_HOME}/second folder"
    cp "$BOOTSTRAP_SCRIPT" "${FIXTURE}/bin/bootstrap-t3-projects.sh"

    # Records each call. Reports the folder in $EXISTING as a project already,
    # and fails for the folder in $BROKEN, as the real command does.
    cat > "${TEST_BIN}/t3" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${CALLS}/t3"
case "$3" in
    "${EXISTING:-}") echo "ERROR (#1): ProjectAlreadyExistsError: exists" >&2; exit 1 ;;
    "${BROKEN:-}") echo "ERROR (#1): DatabaseError: locked" >&2; exit 1 ;;
esac
STUB
    chmod +x "${TEST_BIN}/t3"
}

teardown() {
    rm -rf "$TEST_ROOT"
}

write_list() {
    printf '%s\n' "$@" > "${FIXTURE}/llm/t3/projects.conf"
}

run_bootstrap() {
    run env HOME="$TEST_HOME" CALLS="$CALLS" EXISTING="${EXISTING:-}" BROKEN="${BROKEN:-}" \
        PATH="${TEST_BIN}:/usr/bin:/bin" bash "${FIXTURE}/bin/bootstrap-t3-projects.sh"
}

@test "T3 bootstrap adds listed folders in order" {
    write_list '# Comment' '' '  ~/first  ' "${TEST_HOME}/second folder"

    run_bootstrap

    [[ "$status" -eq 0 ]] || false
    [[ "$(cat "${CALLS}/t3")" == \
       "project add ${TEST_HOME}/first"$'\n'"project add ${TEST_HOME}/second folder" ]] || false
}

@test "T3 bootstrap adds the target of a linked folder" {
    ln -s "${TEST_HOME}/first" "${TEST_HOME}/link"
    write_list '~/link'

    run_bootstrap

    [[ "$status" -eq 0 ]] || false
    [[ "$(cat "${CALLS}/t3")" == "project add ${TEST_HOME}/first" ]] || false
}

@test "T3 bootstrap continues past existing projects and missing folders" {
    EXISTING="${TEST_HOME}/first"
    write_list '~/first' '~/missing' '~/second folder'

    run_bootstrap

    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"Already a project: ${TEST_HOME}/first"* ]] || false
    [[ "$output" == *"Skipping, no such folder: ${TEST_HOME}/missing"* ]] || false
    [[ "$output" == *"Added: ${TEST_HOME}/second folder"* ]] || false
}

@test "T3 bootstrap stops and shows any other error" {
    BROKEN="${TEST_HOME}/first"
    write_list '~/first' '~/second folder'

    run_bootstrap

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"DatabaseError: locked"* ]] || false
    [[ "$(cat "${CALLS}/t3")" == "project add ${TEST_HOME}/first" ]] || false
}

@test "T3 bootstrap fails clearly without the t3 command" {
    run env PATH="/usr/bin:/bin" bash "$BOOTSTRAP_SCRIPT"

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"the t3 command is required"* ]] || false
}
