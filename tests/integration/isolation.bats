#!/usr/bin/env bats
# The integration test must leave the checkout it runs from untouched, on
# success and on failure. Each case runs it from a disposable outer checkout
# seeded with sentinel install state.

setup() {
    command -v git >/dev/null || skip "git is required"
    REPOSITORY_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    TEST_ROOT="$(mktemp -d "${BATS_TEST_TMPDIR}/isolation.XXXXXX")"
    OUTER="${TEST_ROOT}/outer"
    mkdir "$OUTER"
    "${REPOSITORY_ROOT}/tests/copy-working-tree.sh" "$REPOSITORY_ROOT" "$OUTER"
    git -C "$OUTER" init -q

    printf 'sentinel-profile\n' > "${OUTER}/.active-profile"
    chmod 640 "${OUTER}/.active-profile"
    printf '/sentinel/manifest/entry\n' > "${OUTER}/.link-manifest"
    chmod 604 "${OUTER}/.link-manifest"
    mkdir -p "${OUTER}/.git/hooks"
    printf '#!/bin/sh\necho sentinel hook\n' > "${OUTER}/.git/hooks/pre-commit"
    chmod 700 "${OUTER}/.git/hooks/pre-commit"
    SENTINELS_BEFORE="$(sentinels)"
}

teardown() {
    rm -rf "$TEST_ROOT"
}

# Type, mode and checksum of each sentinel, without following links.
sentinels() {
    local path
    for path in .active-profile .link-manifest .git/hooks/pre-commit; do
        if [[ -L "${OUTER}/${path}" ]]; then
            printf '%s link %s\n' "$path" "$(readlink "${OUTER}/${path}")"
        else
            printf '%s %s %s\n' "$path" "$(ls -ln "${OUTER}/${path}" | cut -c1-10)" \
                "$(cksum < "${OUTER}/${path}")"
        fi
    done
}

@test "a successful integration run leaves the outer checkout untouched" {
    run "${OUTER}/tests/integration.sh"

    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"Integration test passed."* ]] || false
    [[ "$(sentinels)" == "$SENTINELS_BEFORE" ]] || false
}

@test "a failed integration run leaves the outer checkout untouched" {
    # The installer fails after the copy is made, as an interrupted or broken
    # run would.
    printf '#!/usr/bin/env bash\nexit 3\n' > "${OUTER}/install.sh"

    run "${OUTER}/tests/integration.sh"

    [[ "$status" -ne 0 ]] || false
    [[ "$output" != *"Integration test passed."* ]] || false
    [[ "$(sentinels)" == "$SENTINELS_BEFORE" ]] || false
}
