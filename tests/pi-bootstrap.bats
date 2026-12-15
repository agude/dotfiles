#!/usr/bin/env bats

setup() {
    TEST_ROOT="$(mktemp -d "${BATS_TEST_TMPDIR}/pi-bootstrap.XXXXXX")"
    TEST_BIN="${TEST_ROOT}/bin"
    CALLS="${TEST_ROOT}/calls"
    BOOTSTRAP_SCRIPT="${BATS_TEST_DIRNAME}/../bin/bootstrap-pi-packages.sh"
    mkdir -p "$TEST_BIN" "$CALLS"

    cat > "${TEST_BIN}/pi" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${CALLS}/pi"
EOF
    chmod +x "${TEST_BIN}/pi"
}

teardown() {
    rm -rf "$TEST_ROOT"
}

# A fixture repository with its own manifest, so the selection logic is
# tested independently of the shipped package list.
make_fixture_manifest() {
    FIXTURE="${TEST_ROOT}/dotfiles"
    mkdir -p "${FIXTURE}/bin" "${FIXTURE}/llm/pi"
    cp "$BOOTSTRAP_SCRIPT" "${FIXTURE}/bin/bootstrap-pi-packages.sh"
    printf '%s\n' \
        '# Leading comment' \
        '' \
        '   npm:first-package@1.2.3   ' \
        '	# Indented comment' \
        > "${FIXTURE}/llm/pi/packages.conf"
    # The final row has no terminating newline.
    printf '\tnpm:second-package@4.5.6' >> "${FIXTURE}/llm/pi/packages.conf"
}

@test "Pi bootstrap installs manifest packages in order" {
    make_fixture_manifest

    run env CALLS="$CALLS" PATH="${TEST_BIN}:/usr/bin:/bin" \
        bash "${FIXTURE}/bin/bootstrap-pi-packages.sh"

    [[ "$status" -eq 0 ]] || false
    [[ "$(cat "${CALLS}/pi")" == \
       "install npm:first-package@1.2.3"$'\n'"install npm:second-package@4.5.6" ]] || false
}

@test "Pi bootstrap stops at the first failed install" {
    make_fixture_manifest
    cat > "${TEST_BIN}/pi" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${CALLS}/pi"
exit 7
EOF

    run env CALLS="$CALLS" PATH="${TEST_BIN}:/usr/bin:/bin" \
        bash "${FIXTURE}/bin/bootstrap-pi-packages.sh"

    [[ "$status" -eq 7 ]] || false
    [[ "$(cat "${CALLS}/pi")" == "install npm:first-package@1.2.3" ]] || false
}

@test "the shipped Pi manifest pins at least one package" {
    manifest="${BATS_TEST_DIRNAME}/../llm/pi/packages.conf"

    run grep -Ec '^[[:space:]]*[^#[:space:]][^[:space:]]*@[0-9]' "$manifest"
    [[ "$status" -eq 0 ]] || false
    [[ "$output" -ge 1 ]] || false
    # Every package row carries a version.
    run grep -Ev '^[[:space:]]*(#|$)|@[0-9]' "$manifest"
    [[ -z "$output" ]] || false
}

@test "Pi bootstrap fails clearly without Pi" {
    run env PATH="/usr/bin:/bin" bash "$BOOTSTRAP_SCRIPT"

    [[ "$status" -ne 0 ]] || false
    [[ "$output" == *"Pi is required"* ]] || false
}

@test "Pi bootstrap finds its manifest through installed links" {
    script="$(cd "$(dirname "$BOOTSTRAP_SCRIPT")" && pwd)/bootstrap-pi-packages.sh"
    unrelated="${TEST_ROOT}/unrelated"
    absolute_bin="${TEST_ROOT}/home/bin"
    relative_bin="${TEST_ROOT}/relative/bin"
    mkdir -p "$unrelated" "$absolute_bin" "$relative_bin"
    ln -s "$script" "${absolute_bin}/bootstrap-pi-packages"
    # A relative link text resolves against the link's own physical
    # directory (on macOS, /var is itself a link to /private/var).
    ln -s "$(python3 -c 'import os, sys; print(os.path.relpath(*sys.argv[1:]))' \
        "$script" "$(cd "$relative_bin" && pwd -P)")" "${relative_bin}/bootstrap-pi-packages"

    cd "$unrelated"
    calls=()
    for entry in "$script" "${absolute_bin}/bootstrap-pi-packages" \
                 "${relative_bin}/bootstrap-pi-packages"; do
        rm -f "${CALLS}/pi"
        run env CALLS="$CALLS" PATH="${TEST_BIN}:/usr/bin:/bin" bash "$entry"
        [[ "$status" -eq 0 ]] || false
        calls+=("$(cat "${CALLS}/pi")")
    done

    [[ -n "${calls[0]}" ]] || false
    [[ "${calls[1]}" == "${calls[0]}" ]] || false
    [[ "${calls[2]}" == "${calls[0]}" ]] || false
}
