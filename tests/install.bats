#!/usr/bin/env bats

setup() {
    REPOSITORY_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    TEST_ROOT="$(mktemp -d)"
    FIXTURE_REPOSITORY="${TEST_ROOT}/dotfiles"
    TEST_HOME="${TEST_ROOT}/home"
    TEST_BIN="${TEST_ROOT}/bin"

    mkdir -p "${FIXTURE_REPOSITORY}/config/firefox" \
             "${FIXTURE_REPOSITORY}/config/systemd/user" \
             "${FIXTURE_REPOSITORY}/llm/codex" \
             "${FIXTURE_REPOSITORY}/llm/johnnydecimal" \
             "${FIXTURE_REPOSITORY}/profiles" \
             "${FIXTURE_REPOSITORY}/shared/sharedrc.d" \
             "${FIXTURE_REPOSITORY}/bin" \
             "${FIXTURE_REPOSITORY}/fixture" \
             "$TEST_BIN" \
             "$TEST_HOME"
    cp "${REPOSITORY_ROOT}/install.sh" "${FIXTURE_REPOSITORY}/install.sh"
    chmod +x "${FIXTURE_REPOSITORY}/install.sh"

    create_default_profile
    create_disabled_profile
    create_shell_profile
    create_vim_profile
    create_scripts_profile
    create_codex_profile
    create_deployment_profile
    create_link_map
    printf 'fixture\n' > "${FIXTURE_REPOSITORY}/fixture/source"
    printf 'user prefs\n' > "${FIXTURE_REPOSITORY}/config/firefox/user.js"
    printf 'downloads service\n' > "${FIXTURE_REPOSITORY}/config/systemd/user/empty-downloads.service"
    printf 'firefox service\n' > "${FIXTURE_REPOSITORY}/config/systemd/user/firefox-quit.service"
    printf 'personality = "pragmatic"\n' > "${FIXTURE_REPOSITORY}/llm/codex/agude.config.toml"
    cp "${REPOSITORY_ROOT}/llm/johnnydecimal/config.json" \
        "${FIXTURE_REPOSITORY}/llm/johnnydecimal/config.json"
    printf 'export PLATFORM=linux\n' > \
        "${FIXTURE_REPOSITORY}/shared/sharedrc.d/000.set_platform.sh"
    cp "${REPOSITORY_ROOT}/shared/sharedrc.d/001.xdg_base_directory.sh" \
        "${FIXTURE_REPOSITORY}/shared/sharedrc.d/001.xdg_base_directory.sh"
}

teardown() {
    rm -rf "$TEST_ROOT"
}

create_default_profile() {
    cat > "${FIXTURE_REPOSITORY}/profiles/default.sh" <<'EOF'
INSTALL_SHELL=false
INSTALL_VIM=false
INSTALL_GIT=false
INSTALL_SCRIPTS=false
INSTALL_GUI=false
INSTALL_LLM=false
INSTALL_CLEANUP=false
INSTALL_FIXTURE=true

CLAUDE_SETTINGS_REL=""
CODEX_SETTINGS_REL=""
CODEX_AGENTS_REL=""
PI_AGENTS_REL=""
EOF
}

create_disabled_profile() {
    cat > "${FIXTURE_REPOSITORY}/profiles/disabled.sh" <<'EOF'
INSTALL_FIXTURE=false
EOF
}

create_shell_profile() {
    cat > "${FIXTURE_REPOSITORY}/profiles/shell.sh" <<'EOF'
INSTALL_SHELL=true
EOF
}

create_vim_profile() {
    cat > "${FIXTURE_REPOSITORY}/profiles/vim.sh" <<'EOF'
INSTALL_VIM=true
EOF
}

create_scripts_profile() {
    cat > "${FIXTURE_REPOSITORY}/profiles/scripts.sh" <<'EOF'
INSTALL_SCRIPTS=true
EOF
}

create_codex_profile() {
    cat > "${FIXTURE_REPOSITORY}/profiles/codex.sh" <<'EOF'
INSTALL_LLM=true
EOF
}

create_deployment_profile() {
    cat > "${FIXTURE_REPOSITORY}/profiles/deployment.sh" <<'EOF'
INSTALL_GUI=true
INSTALL_CLEANUP=true
EOF
}

create_link_map() {
    cat > "${FIXTURE_REPOSITORY}/links.conf" <<'EOF'
${HOME}/.fixture-link | fixture/source  | fixture
${HOME}/.fixture-dir/config | fixture/source | fixture
${HOME}/.missing-link | fixture/missing | fixture
${XDG_CONFIG_HOME}/opencode/AGENTS.md | llm/AGENTS.md | llm
EOF
}

run_installer() {
    run env HOME="$TEST_HOME" \
        XDG_CONFIG_HOME="${TEST_HOME}/.config" \
        PATH="${TEST_BIN}:${PATH}" \
        bash "${FIXTURE_REPOSITORY}/install.sh" "$@"
}

assert_single_result() {
    [[ -n "$output" ]] || false
    [[ "$output" != *$'\n'* ]] || false
}

@test "installer creates the expected link and manifest" {
    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ -L "${TEST_HOME}/.fixture-link" ]] || false
    [[ "$(readlink "${TEST_HOME}/.fixture-link")" == "${FIXTURE_REPOSITORY}/fixture/source" ]] || false
    grep -Fxq "${TEST_HOME}/.fixture-link" "${FIXTURE_REPOSITORY}/.link-manifest"
    [[ "$(<"${FIXTURE_REPOSITORY}/.active-profile")" == "default" ]] || false
    run find "$FIXTURE_REPOSITORY" -maxdepth 1 -name '*.dotfiles-tmp.*'
    [[ -z "$output" ]] || false
}

@test "installer is idempotent" {
    run_installer --profile default
    [[ "$status" -eq 0 ]] || false

    run_installer
    [[ "$status" -eq 0 ]] || false
    [[ "$output" != *"Backing up"* ]] || false
    [[ "$output" != *"Updating"* ]] || false
}

@test "installer backs up a real file" {
    printf 'local\n' > "${TEST_HOME}/.fixture-link"

    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ -L "${TEST_HOME}/.fixture-link" ]] || false
    run find "$TEST_HOME" -maxdepth 1 -type f -name '.fixture-link.dotfiles-backup.*'
    [[ "$status" -eq 0 ]] || false
    assert_single_result
    backup_path="$output"
    grep -Fxq 'local' "$backup_path"
}

@test "installer backs up a real directory" {
    mkdir "${TEST_HOME}/.fixture-link"
    printf 'local\n' > "${TEST_HOME}/.fixture-link/marker"

    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ -L "${TEST_HOME}/.fixture-link" ]] || false
    run find "$TEST_HOME" -maxdepth 1 -type d -name '.fixture-link.dotfiles-backup.*'
    [[ "$status" -eq 0 ]] || false
    assert_single_result
    backup_path="$output"
    grep -Fxq 'local' "${backup_path}/marker"
}

@test "installer backs up a foreign parent symlink" {
    foreign_directory="${TEST_ROOT}/foreign"
    mkdir "$foreign_directory"
    printf 'foreign\n' > "${foreign_directory}/marker"
    ln -s "$foreign_directory" "${TEST_HOME}/.fixture-dir"

    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ -d "${TEST_HOME}/.fixture-dir" ]] || false
    [[ ! -L "${TEST_HOME}/.fixture-dir" ]] || false
    grep -Fxq 'foreign' "${foreign_directory}/marker"
    run find "$TEST_HOME" -maxdepth 1 -type l -name '.fixture-dir.dotfiles-backup.*'
    [[ "$status" -eq 0 ]] || false
    assert_single_result
    backup_path="$output"
    [[ "$(readlink "$backup_path")" == "$foreign_directory" ]] || false
}

@test "installer replaces a managed parent symlink" {
    managed_directory="${FIXTURE_REPOSITORY}/fixture/old-parent"
    mkdir "$managed_directory"
    ln -s "$managed_directory" "${TEST_HOME}/.fixture-dir"

    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ -d "${TEST_HOME}/.fixture-dir" ]] || false
    [[ ! -L "${TEST_HOME}/.fixture-dir" ]] || false
    run find "$TEST_HOME" -maxdepth 1 -name '.fixture-dir.dotfiles-backup.*'
    [[ "$status" -eq 0 ]] || false
    [[ -z "$output" ]] || false
}

@test "installer backs up and manages deployed configuration files" {
    firefox_root="${TEST_HOME}/.mozilla/firefox"
    first_profile="${firefox_root}/alpha.default-release"
    second_profile="${firefox_root}/beta.default-release"
    systemd_directory="${TEST_HOME}/.config/systemd/user"
    mkdir -p "$first_profile" "$second_profile" "$systemd_directory"
    printf 'local prefs\n' > "${first_profile}/user.js"
    printf 'local service\n' > "${systemd_directory}/empty-downloads.service"
    printf '#!/usr/bin/env bash\n' > "${TEST_BIN}/firefox"
    printf '#!/usr/bin/env bash\n' > "${TEST_BIN}/systemctl"
    chmod +x "${TEST_BIN}/firefox" "${TEST_BIN}/systemctl"

    run_installer --profile deployment

    [[ "$status" -eq 0 ]] || false
    [[ -L "${first_profile}/user.js" ]] || false
    [[ -L "${second_profile}/user.js" ]] || false
    [[ -L "${systemd_directory}/empty-downloads.service" ]] || false
    [[ -L "${systemd_directory}/firefox-quit.service" ]] || false
    run find "$first_profile" -maxdepth 1 -type f -name 'user.js.dotfiles-backup.*'
    [[ "$status" -eq 0 ]] || false
    assert_single_result
    backup_path="$output"
    grep -Fxq 'local prefs' "$backup_path"
    run find "$systemd_directory" -maxdepth 1 -type f \
        -name 'empty-downloads.service.dotfiles-backup.*'
    [[ "$status" -eq 0 ]] || false
    assert_single_result
    backup_path="$output"
    grep -Fxq 'local service' "$backup_path"
}

@test "profile switch removes deployed configuration links" {
    firefox_profile="${TEST_HOME}/.mozilla/firefox/alpha.default-release"
    mkdir -p "$firefox_profile"
    printf '#!/usr/bin/env bash\n' > "${TEST_BIN}/firefox"
    printf '#!/usr/bin/env bash\n' > "${TEST_BIN}/systemctl"
    chmod +x "${TEST_BIN}/firefox" "${TEST_BIN}/systemctl"

    run_installer --profile deployment
    [[ "$status" -eq 0 ]] || false

    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ ! -e "${firefox_profile}/user.js" ]] || false
    [[ ! -e "${TEST_HOME}/.config/systemd/user/empty-downloads.service" ]] || false
    [[ ! -e "${TEST_HOME}/.config/systemd/user/firefox-quit.service" ]] || false
}

@test "installer rejects extensionless script name collisions before linking" {
    printf '#!/usr/bin/env bash\n' > "${FIXTURE_REPOSITORY}/bin/report.sh"
    printf '#!/usr/bin/env python3\n' > "${FIXTURE_REPOSITORY}/bin/report.py"

    run_installer --profile scripts

    [[ "$status" -ne 0 ]] || false
    [[ "$output" == *"bin command name collision for 'report'"* ]] || false
    [[ "$output" == *"report.sh"* ]] || false
    [[ "$output" == *"report.py"* ]] || false
    [[ ! -e "${TEST_HOME}/.fixture-link" ]] || false
    [[ ! -e "${TEST_HOME}/bin/report" ]] || false
}

@test "normal installation does not run plugin network commands" {
    export NETWORK_MARKER="${TEST_ROOT}/network-command-ran"
    cat > "${TEST_BIN}/curl" <<'EOF'
#!/usr/bin/env bash
: > "$NETWORK_MARKER"
EOF
    cat > "${TEST_BIN}/nvim" <<'EOF'
#!/usr/bin/env bash
: > "$NETWORK_MARKER"
EOF
    chmod +x "${TEST_BIN}/curl" "${TEST_BIN}/nvim"

    run_installer --profile vim

    [[ "$status" -eq 0 ]] || false
    [[ ! -e "$NETWORK_MARKER" ]] || false

    run_installer

    [[ "$status" -eq 0 ]] || false
    [[ ! -e "$NETWORK_MARKER" ]] || false
}

@test "installer initializes XDG application directories" {
    run_installer --profile shell

    [[ "$status" -eq 0 ]] || false
    [[ -d "${TEST_HOME}/.config/jupyter" ]] || false
    [[ -d "${TEST_HOME}/.config/gimp" ]] || false
    [[ -d "${TEST_HOME}/.config/gnupg" ]] || false

    if stat -f '%Lp' "${TEST_HOME}/.config/gnupg" >/dev/null 2>&1; then
        run stat -f '%Lp' "${TEST_HOME}/.config/gnupg"
    else
        run stat -c '%a' "${TEST_HOME}/.config/gnupg"
    fi
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == "700" ]] || false
}

@test "dry-run does not initialize XDG application directories" {
    run_installer --dry-run --profile shell

    [[ "$status" -eq 0 ]] || false
    [[ ! -e "${TEST_HOME}/.config/jupyter" ]] || false
    [[ ! -e "${TEST_HOME}/.config/gimp" ]] || false
    [[ ! -e "${TEST_HOME}/.config/gnupg" ]] || false
}

@test "installer creates a mutable local Codex profile" {
    run_installer --profile codex

    local_profile="${TEST_HOME}/.codex/agude.config.toml"
    [[ "$status" -eq 0 ]] || false
    [[ -f "$local_profile" ]] || false
    [[ ! -L "$local_profile" ]] || false
    grep -Fxq 'personality = "pragmatic"' "$local_profile"
}

@test "installer creates a mutable local Johnny Decimal config" {
    run_installer --profile codex

    local_config="${TEST_HOME}/.config/johnnydecimal/config.json"
    [[ "$status" -eq 0 ]] || false
    [[ -f "$local_config" ]] || false
    [[ ! -L "$local_config" ]] || false
    cmp -s "${FIXTURE_REPOSITORY}/llm/johnnydecimal/config.json" "$local_config"
}

@test "installer preserves existing local Codex state" {
    run_installer --profile codex
    [[ "$status" -eq 0 ]] || false
    local_profile="${TEST_HOME}/.codex/agude.config.toml"
    printf '\n[projects."/test"]\ntrust_level = "trusted"\n' >> "$local_profile"

    run_installer

    [[ "$status" -eq 0 ]] || false
    grep -Fxq '[projects."/test"]' "$local_profile"
}

@test "installer migrates a managed Codex profile symlink" {
    local_profile="${TEST_HOME}/.codex/agude.config.toml"
    mkdir -p "${TEST_HOME}/.codex"
    printf '\n[hooks.state]\n' >> "${FIXTURE_REPOSITORY}/llm/codex/agude.config.toml"
    ln -s "${FIXTURE_REPOSITORY}/llm/codex/agude.config.toml" "$local_profile"

    run_installer --profile codex

    [[ "$status" -eq 0 ]] || false
    [[ -f "$local_profile" ]] || false
    [[ ! -L "$local_profile" ]] || false
    grep -Fxq '[hooks.state]' "$local_profile"
    if stat -f '%Lp' "$local_profile" >/dev/null 2>&1; then
        run stat -f '%Lp' "$local_profile"
    else
        run stat -c '%a' "$local_profile"
    fi
    [[ "$status" -eq 0 ]] || false
    [[ "$output" == "600" ]] || false
}

@test "installer preserves a foreign Codex profile symlink" {
    foreign_profile="${TEST_ROOT}/foreign-codex-profile.toml"
    local_profile="${TEST_HOME}/.codex/agude.config.toml"
    mkdir -p "${TEST_HOME}/.codex"
    printf 'foreign = true\n' > "$foreign_profile"
    ln -s "$foreign_profile" "$local_profile"

    run_installer --profile codex

    [[ "$status" -eq 0 ]] || false
    [[ -L "$local_profile" ]] || false
    [[ "$(readlink "$local_profile")" == "$foreign_profile" ]] || false
    [[ "$output" == *"foreign config symlink exists, skipping"* ]] || false
}

@test "installer excludes missing sources from the manifest" {
    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ ! -e "${TEST_HOME}/.missing-link" ]] || false
    run grep -Fq "${TEST_HOME}/.missing-link" "${FIXTURE_REPOSITORY}/.link-manifest"
    [[ "$status" -eq 1 ]] || false
}

@test "dry run does not change the filesystem" {
    run_installer --dry-run --profile default

    [[ "$status" -eq 0 ]] || false
    [[ ! -e "${TEST_HOME}/.fixture-link" ]] || false
    [[ ! -e "${FIXTURE_REPOSITORY}/.active-profile" ]] || false
    [[ ! -e "${FIXTURE_REPOSITORY}/.link-manifest" ]] || false
}

@test "installer rejects unknown link groups before linking" {
    printf '${HOME}/.invalid-link | fixture/source | typo\n' >> \
        "${FIXTURE_REPOSITORY}/links.conf"

    run_installer --profile default

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"links.conf:5: unknown group 'typo'"* ]] || false
    [[ ! -e "${TEST_HOME}/.fixture-link" ]] || false
    [[ ! -e "${TEST_HOME}/.invalid-link" ]] || false
}

@test "show reports an ephemeral profile without installing" {
    run_installer --show --profile shell

    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"Profile: shell"* ]] || false
    [[ "$output" == *"  + shell"* ]] || false
    [[ "$output" == *"  - vim  (disabled)"* ]] || false
    [[ ! -e "${TEST_HOME}/.fixture-link" ]] || false
    [[ ! -e "${FIXTURE_REPOSITORY}/.active-profile" ]] || false
    [[ ! -e "${FIXTURE_REPOSITORY}/.link-manifest" ]] || false
}

@test "profile switch removes only the managed link" {
    run_installer --profile default
    [[ "$status" -eq 0 ]] || false
    [[ -L "${TEST_HOME}/.fixture-link" ]] || false

    run_installer --profile disabled

    [[ "$status" -eq 0 ]] || false
    [[ ! -e "${TEST_HOME}/.fixture-link" ]] || false
    [[ "$(<"${FIXTURE_REPOSITORY}/.active-profile")" == "disabled" ]] || false
}

@test "installer links OpenCode global instructions" {
    printf 'shared instructions\n' > "${FIXTURE_REPOSITORY}/llm/AGENTS.md"
    run_installer --profile codex

    instructions="${TEST_HOME}/.config/opencode/AGENTS.md"
    [[ "$status" -eq 0 ]] || false
    [[ -L "$instructions" ]] || false
    [[ "$(readlink "$instructions")" == "${FIXTURE_REPOSITORY}/llm/AGENTS.md" ]] || false
}

@test "installer initializes Pi settings and links extensions" {
    mkdir -p "${FIXTURE_REPOSITORY}/llm/pi/extensions"
    cp "${REPOSITORY_ROOT}/llm/pi/settings.json" \
        "${FIXTURE_REPOSITORY}/llm/pi/settings.json"
    cp "${REPOSITORY_ROOT}/llm/pi/models.json" \
        "${FIXTURE_REPOSITORY}/llm/pi/models.json"
    cp "${REPOSITORY_ROOT}/llm/pi/extensions/status-footer.ts" \
        "${FIXTURE_REPOSITORY}/llm/pi/extensions/status-footer.ts"
    run_installer --profile codex

    settings="${TEST_HOME}/.pi/agent/settings.json"
    models="${TEST_HOME}/.pi/agent/models.json"
    footer="${TEST_HOME}/.pi/agent/extensions/status-footer.ts"
    [[ "$status" -eq 0 ]] || false
    [[ -f "$settings" ]] || false
    [[ ! -L "$settings" ]] || false
    cmp -s "${FIXTURE_REPOSITORY}/llm/pi/settings.json" "$settings"
    [[ -f "$models" ]] || false
    [[ ! -L "$models" ]] || false
    cmp -s "${FIXTURE_REPOSITORY}/llm/pi/models.json" "$models"
    [[ -L "$footer" ]] || false
    [[ "$(readlink "$footer")" == "${FIXTURE_REPOSITORY}/llm/pi/extensions/status-footer.ts" ]] || false
}

@test "installer preserves existing local Pi settings" {
    mkdir -p "${FIXTURE_REPOSITORY}/llm/pi/extensions"
    cp "${REPOSITORY_ROOT}/llm/pi/settings.json" \
        "${FIXTURE_REPOSITORY}/llm/pi/settings.json"
    cp "${REPOSITORY_ROOT}/llm/pi/models.json" \
        "${FIXTURE_REPOSITORY}/llm/pi/models.json"
    run_installer --profile codex
    [[ "$status" -eq 0 ]] || false
    settings="${TEST_HOME}/.pi/agent/settings.json"
    models="${TEST_HOME}/.pi/agent/models.json"
    printf '\n  "localSetting": true\n' >> "$settings"
    printf '\n  "localModel": true\n' >> "$models"

    run_installer

    [[ "$status" -eq 0 ]] || false
    grep -Fq '"localSetting": true' "$settings"
    grep -Fq '"localModel": true' "$models"
}

@test "installer backs up a link whose text escapes the repository" {
    # Regression I1: "$DOTFILES_DIR/../x" starts with the repository path
    # but points outside it, so it is foreign and must be backed up.
    printf 'foreign\n' > "${TEST_ROOT}/outside-file"
    ln -s "${FIXTURE_REPOSITORY}/../outside-file" "${TEST_HOME}/.fixture-link"

    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ "$(readlink "${TEST_HOME}/.fixture-link")" == "${FIXTURE_REPOSITORY}/fixture/source" ]] || false
    run find "$TEST_HOME" -maxdepth 1 -type l -name '.fixture-link.dotfiles-backup.*'
    [[ "$status" -eq 0 ]] || false
    assert_single_result
    [[ "$(readlink "$output")" == "${FIXTURE_REPOSITORY}/../outside-file" ]] || false
}

@test "macOS deploys Firefox preferences without a CLI and preserves local backups" {
    printf 'export PLATFORM=mac\n' > \
        "${FIXTURE_REPOSITORY}/shared/sharedrc.d/000.set_platform.sh"
    firefox_profile="${TEST_HOME}/Library/Application Support/Firefox/Profiles/alpha.default-release"
    launch_agents="${TEST_HOME}/Library/LaunchAgents"
    plist="${launch_agents}/com.user.empty-downloads.plist"
    mkdir -p "$firefox_profile" "$launch_agents" "${FIXTURE_REPOSITORY}/config/launchd"
    cp "${REPOSITORY_ROOT}/config/launchd/com.user.empty-downloads.plist" \
        "${FIXTURE_REPOSITORY}/config/launchd/com.user.empty-downloads.plist"
    printf 'local prefs\n' > "${firefox_profile}/user.js"
    printf 'local agent\n' > "$plist"
    printf '#!/bin/sh\nexit 0\n' > "${TEST_BIN}/launchctl"
    chmod +x "${TEST_BIN}/launchctl"

    run_installer --profile deployment --dry-run
    [[ "$status" -eq 0 ]] || false
    [[ ! -L "${firefox_profile}/user.js" ]] || false
    [[ ! -L "$plist" ]] || false

    run_installer --profile deployment
    [[ "$status" -eq 0 ]] || false
    [[ "$(readlink "${firefox_profile}/user.js")" == "${FIXTURE_REPOSITORY}/config/firefox/user.js" ]] || false
    [[ -L "$plist" ]] || false
    run find "$firefox_profile" -name 'user.js.dotfiles-backup.*'
    [[ "${#lines[@]}" -eq 1 ]] || false
    [[ "$(cat "$output")" == 'local prefs' ]] || false

    run_installer --profile deployment
    [[ "$status" -eq 0 ]] || false
    run find "$launch_agents" -name '*.dotfiles-backup.*'
    [[ "${#lines[@]}" -eq 1 ]] || false
    [[ "$(cat "$output")" == 'local agent' ]] || false

    run_installer --profile default
    [[ "$status" -eq 0 ]] || false
    [[ ! -L "${firefox_profile}/user.js" ]] || false
    [[ ! -L "$plist" ]] || false
}

@test "macOS does not create a Firefox profile before first browser launch" {
    printf 'export PLATFORM=mac\n' > \
        "${FIXTURE_REPOSITORY}/shared/sharedrc.d/000.set_platform.sh"
    run_installer --profile deployment
    [[ "$status" -eq 0 ]] || false
    [[ ! -e "${TEST_HOME}/Library/Application Support/Firefox" ]] || false
}

# Type, mode and content of every path under a root, without following links.
tree_state() {
    local root="$1"
    (
        cd "$root"
        find . -print | LC_ALL=C sort | while IFS= read -r path; do
            if [[ -L "$path" ]]; then
                printf '%s link %s\n' "$path" "$(readlink "$path")"
            elif [[ -d "$path" ]]; then
                printf '%s dir %s\n' "$path" "$(ls -lnd "$path" | cut -c1-10)"
            else
                printf '%s file %s %s\n' "$path" "$(ls -ln "$path" | cut -c1-10)" \
                    "$(cksum < "$path")"
            fi
        done
    )
}

install_state() {
    local name
    for name in .active-profile .link-manifest; do
        if [[ -e "${FIXTURE_REPOSITORY}/${name}" ]]; then
            printf '%s: %s\n' "$name" "$(cksum < "${FIXTURE_REPOSITORY}/${name}")"
        else
            printf '%s: absent\n' "$name"
        fi
    done
    tree_state "$TEST_HOME"
}

@test "show without a saved profile reports the default and saves nothing" {
    run_installer --show < /dev/null

    [[ "$status" -eq 0 ]] || false
    [[ "$output" == *"Profile: default"* ]] || false
    [[ "$output" != *"Saved profile"* ]] || false
    [[ ! -e "${FIXTURE_REPOSITORY}/.active-profile" ]] || false
    [[ ! -e "${FIXTURE_REPOSITORY}/.link-manifest" ]] || false
    [[ ! -e "${TEST_HOME}/.fixture-link" ]] || false
}

@test "failed link-map validation keeps the previous profile, manifest and home" {
    run_installer --profile disabled
    [[ "$status" -eq 0 ]] || false
    run_installer --profile default
    [[ "$status" -eq 0 ]] || false
    printf '${HOME}/.invalid-link | fixture/source | typo\n' >> \
        "${FIXTURE_REPOSITORY}/links.conf"
    before="$(install_state)"

    run_installer --profile disabled

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"unknown group 'typo'"* ]] || false
    [[ "$(install_state)" == "$before" ]] || false
    [[ "$(cat "${FIXTURE_REPOSITORY}/.active-profile")" == "default" ]] || false
}

@test "failed script-name validation keeps the previous profile" {
    run_installer --profile default
    [[ "$status" -eq 0 ]] || false
    printf '#!/usr/bin/env bash\n' > "${FIXTURE_REPOSITORY}/bin/report.sh"
    printf '#!/usr/bin/env python3\n' > "${FIXTURE_REPOSITORY}/bin/report.py"
    before="$(install_state)"

    run_installer --profile scripts

    [[ "$status" -ne 0 ]] || false
    [[ "$(install_state)" == "$before" ]] || false
}

@test "installer links a final row without a terminating newline" {
    printf '${HOME}/.fixture-link | fixture/source | fixture' > \
        "${FIXTURE_REPOSITORY}/links.conf"

    run_installer --profile default
    [[ "$status" -eq 0 ]] || false
    [[ "$(readlink "${TEST_HOME}/.fixture-link")" == "${FIXTURE_REPOSITORY}/fixture/source" ]] || false
    first="$(install_state)"
    [[ "$(cat "${FIXTURE_REPOSITORY}/.link-manifest")" == "${TEST_HOME}/.fixture-link" ]] || false

    run_installer
    [[ "$status" -eq 0 ]] || false
    [[ "$(install_state)" == "$first" ]] || false

    # The same row with a newline produces the same manifest and links.
    printf '\n' >> "${FIXTURE_REPOSITORY}/links.conf"
    run_installer
    [[ "$status" -eq 0 ]] || false
    [[ "$(install_state)" == "$first" ]] || false
}

@test "installer rejects an incomplete link-map row before linking" {
    printf '${HOME}/.incomplete-link | fixture/source\n' >> \
        "${FIXTURE_REPOSITORY}/links.conf"
    before="$(install_state)"

    run_installer --profile default

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"links.conf:5: expected 'target | source | groups'"* ]] || false
    [[ "$(install_state)" == "$before" ]] || false
}

@test "installer rejects a row with an empty field before linking" {
    printf '${HOME}/.empty-source |  | fixture\n' >> \
        "${FIXTURE_REPOSITORY}/links.conf"
    before="$(install_state)"

    run_installer --profile default

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"links.conf:5: expected 'target | source | groups'"* ]] || false
    [[ "$(install_state)" == "$before" ]] || false
}

@test "installer rejects duplicate enabled destinations before linking" {
    printf '${HOME}/.fixture-link | fixture/missing | fixture\n' >> \
        "${FIXTURE_REPOSITORY}/links.conf"
    before="$(install_state)"

    run_installer --profile default

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"links.conf:5: duplicate destination ${TEST_HOME}/.fixture-link (also line 1)"* ]] || false
    [[ "$(install_state)" == "$before" ]] || false
}

@test "installer allows a duplicate destination when only one row is enabled" {
    printf '${HOME}/.fixture-link | llm/AGENTS.md | llm\n' >> \
        "${FIXTURE_REPOSITORY}/links.conf"

    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ "$(readlink "${TEST_HOME}/.fixture-link")" == "${FIXTURE_REPOSITORY}/fixture/source" ]] || false
}

@test "skills reach both hosts and leave both after removal" {
    mkdir -p "${FIXTURE_REPOSITORY}/llm/skills/new-skill" \
             "${TEST_HOME}/.claude/skills/local-skill" \
             "${TEST_HOME}/.agents/skills/local-skill"
    printf 'skill\n' > "${FIXTURE_REPOSITORY}/llm/skills/new-skill/SKILL.md"
    printf 'local\n' > "${TEST_HOME}/.claude/skills/local-skill/SKILL.md"
    printf 'local\n' > "${TEST_HOME}/.agents/skills/local-skill/SKILL.md"

    run_installer --profile codex
    [[ "$status" -eq 0 ]] || false
    for host in .claude .agents; do
        [[ "$(readlink "${TEST_HOME}/${host}/skills/new-skill")" == \
           "${FIXTURE_REPOSITORY}/llm/skills/new-skill" ]] || false
    done

    rm -rf "${FIXTURE_REPOSITORY}/llm/skills/new-skill"
    run_installer
    [[ "$status" -eq 0 ]] || false
    for host in .claude .agents; do
        [[ ! -e "${TEST_HOME}/${host}/skills/new-skill" ]] || false
        [[ ! -L "${TEST_HOME}/${host}/skills/new-skill" ]] || false
        [[ "$(cat "${TEST_HOME}/${host}/skills/local-skill/SKILL.md")" == "local" ]] || false
    done
}

@test "installer reads rows after comments and blank lines" {
    cat > "${FIXTURE_REPOSITORY}/links.conf" <<'EOF'
# Leading comment

    # Indented comment
${HOME}/.fixture-link | fixture/source | fixture

# Group lists may contain spaces after commas.
${HOME}/.listed-link | fixture/source | vim, fixture
EOF

    run_installer --profile default

    [[ "$status" -eq 0 ]] || false
    [[ "$(readlink "${TEST_HOME}/.fixture-link")" == "${FIXTURE_REPOSITORY}/fixture/source" ]] || false
    [[ "$(readlink "${TEST_HOME}/.listed-link")" == "${FIXTURE_REPOSITORY}/fixture/source" ]] || false
}

@test "installer rejects a row with an extra field" {
    printf '${HOME}/.extra-link | fixture/source | fixture | extra\n' >> \
        "${FIXTURE_REPOSITORY}/links.conf"
    before="$(install_state)"

    run_installer --profile default

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"links.conf:5: expected 'target | source | groups'"* ]] || false
    [[ "$(install_state)" == "$before" ]] || false
}

@test "installer reports every invalid link-map row" {
    cat >> "${FIXTURE_REPOSITORY}/links.conf" <<'EOF'
${HOME}/.incomplete | fixture/source
${HOME}/.unknown | fixture/source | typo
${HOME}/.empty | ${CLAUDE_SETTINGS_REL} | fixture
${HOME}/.fixture-link | fixture/source | fixture
${HOME}/.incomplete-again | fixture/source
EOF

    run_installer --profile default

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"links.conf:5: expected"* ]] || false
    [[ "$output" == *"links.conf:6: unknown group 'typo'"* ]] || false
    [[ "$output" == *"links.conf:7: source expands to an empty path"* ]] || false
    [[ "$output" == *"links.conf:8: duplicate destination"* ]] || false
    [[ "$output" == *"links.conf:9: expected"* ]] || false
}

@test "installer detects duplicate destinations with spaces and brackets" {
    cat > "${FIXTURE_REPOSITORY}/links.conf" <<'EOF'
${HOME}/dir [1]/link | fixture/source | fixture
${HOME}/other/link | fixture/source | fixture
${HOME}/dir [1]/link | fixture/source | fixture
EOF

    run_installer --profile default

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"links.conf:3: duplicate destination ${TEST_HOME}/dir [1]/link (also line 1)"* ]] || false
}

@test "a dry run after an install reports no changes" {
    run_installer --profile default
    [[ "$status" -eq 0 ]] || false

    run_installer --dry-run

    [[ "$status" -eq 0 ]] || false
    [[ "$output" != *"[dry-run]"* ]] || false
}

@test "skills reach hosts under a HOME with spaces" {
    home="${TEST_ROOT}/home dir [1]"
    mkdir -p "${FIXTURE_REPOSITORY}/llm/skills/new-skill" "$home"
    printf 'skill\n' > "${FIXTURE_REPOSITORY}/llm/skills/new-skill/SKILL.md"

    run env HOME="$home" XDG_CONFIG_HOME="${home}/.config" PATH="${TEST_BIN}:${PATH}" \
        bash "${FIXTURE_REPOSITORY}/install.sh" --profile codex

    [[ "$status" -eq 0 ]] || false
    for host in .claude .agents; do
        [[ "$(readlink "${home}/${host}/skills/new-skill")" == \
           "${FIXTURE_REPOSITORY}/llm/skills/new-skill" ]] || false
    done
}

@test "installer refuses to run without links.conf" {
    run_installer --profile default
    [[ "$status" -eq 0 ]] || false
    [[ -s "${FIXTURE_REPOSITORY}/.link-manifest" ]] || false
    rm "${FIXTURE_REPOSITORY}/links.conf"
    before="$(install_state)"

    run_installer

    [[ "$status" -eq 1 ]] || false
    [[ "$output" == *"links.conf not found"* ]] || false
    [[ "$(install_state)" == "$before" ]] || false
    [[ -L "${TEST_HOME}/.fixture-link" ]] || false
}
