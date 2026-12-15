#!/usr/bin/env bash
# Install the working tree into a throwaway HOME and verify the result.
#
# The checkout under test is never written. Its tracked and untracked
# (non-ignored) files, edits included, are copied into a disposable Git
# repository that serves as DOTFILES_DIR, so the installer's profile,
# manifest and pre-commit hook land there. HOME and every XDG root are
# fresh directories inside the same temporary tree.

set -euo pipefail

SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_ROOT="$(mktemp -d)"
trap 'rm -rf "$WORK_ROOT"' EXIT

DOTFILES_DIR="${WORK_ROOT}/dotfiles"
TEST_HOME="${WORK_ROOT}/home"
mkdir "$DOTFILES_DIR" "$TEST_HOME"

"${SOURCE_DIR}/tests/copy-working-tree.sh" "$SOURCE_DIR" "$DOTFILES_DIR"
git -C "$DOTFILES_DIR" init -q

export HOME="$TEST_HOME"
export XDG_CONFIG_HOME="${TEST_HOME}/.config"
export XDG_DATA_HOME="${TEST_HOME}/.local/share"
export XDG_CACHE_HOME="${TEST_HOME}/.cache"
export XDG_STATE_HOME="${TEST_HOME}/.local/state"
cd "$DOTFILES_DIR"

# Start an interactive shell from a permissive umask and require an effect
# of its startup files: the rc file's umask and an alias from the shared
# modules. A shell that skips or aborts startup fails the probe.
probe_shell() {
    local shell="$1"
    # shellcheck disable=SC2016  # Expanded by the shell under test.
    (umask 022; "$shell" -i -c '[[ "$(umask)" == *077 ]] && alias hs >/dev/null') \
        </dev/null >/dev/null 2>&1
}

# The probe must fail when the shell's rc link is absent, or it proves
# nothing about the installed files.
check_probe() {
    local shell="$1"
    local rc_file="$2"
    probe_shell "$shell"
    mv "$rc_file" "${rc_file}.probe-control"
    if probe_shell "$shell"; then
        echo "Error: ${shell} probe passed without ${rc_file}" >&2
        exit 1
    fi
    mv "${rc_file}.probe-control" "$rc_file"
}

# Keep the first-run profile selection non-interactive when just test runs
# from a terminal.
./install.sh </dev/null
[[ -L "$TEST_HOME/.claude/CLAUDE.md" ]]
[[ "$(readlink "$TEST_HOME/.claude/CLAUDE.md")" == "$DOTFILES_DIR/llm/AGENTS.md" ]]
[[ ! -e "$TEST_HOME/.claude/AGENTS.md" ]]
[[ -L "$TEST_HOME/.codex/themes/eldar.tmTheme" ]]
[[ "$(readlink "$TEST_HOME/.codex/themes/eldar.tmTheme")" == "$DOTFILES_DIR/llm/codex/themes/eldar.tmTheme" ]]
[[ -f "$TEST_HOME/.codex/rules/kb.rules" && ! -L "$TEST_HOME/.codex/rules/kb.rules" ]]
cmp -s "$TEST_HOME/.codex/rules/kb.rules" "$DOTFILES_DIR/llm/codex/rules/kb.rules"
[[ "$(jq '.hooks | length' "$TEST_HOME/.codex/hooks.json")" -eq 0 ]]
[[ ! -e "$TEST_HOME/.codex/hooks.d" ]]
[[ "$(readlink "$DOTFILES_DIR/.git/hooks/pre-commit")" == "$DOTFILES_DIR/bin/pre-commit.sh" ]]
if [[ "$(uname -s)" == "Linux" ]] && command -v systemctl &>/dev/null; then
    [[ -L "$TEST_HOME/.config/systemd/user/kb-sync.service" ]]
    [[ "$(readlink "$TEST_HOME/.config/systemd/user/kb-sync.service")" == "$DOTFILES_DIR/contrib/systemd/kb-sync.service" ]]
    [[ -L "$TEST_HOME/.config/systemd/user/kb-sync.timer" ]]
    grep -Fx 'ExecStart=%h/.local/bin/kb sync' "$DOTFILES_DIR/contrib/systemd/kb-sync.service"
fi
./install.sh
./install.sh --dry-run
./install.sh --profile server
if [[ "$(uname -s)" == "Linux" ]] && command -v systemctl &>/dev/null; then
    [[ -L "$TEST_HOME/.config/systemd/user/kb-sync.service" ]]
    [[ -L "$TEST_HOME/.config/systemd/user/kb-sync.timer" ]]
fi
if command -v nvim &>/dev/null; then
    nvim --headless +qall
elif command -v vim &>/dev/null; then
    vim -T dumb -i NONE -c qall! 2>/dev/null
fi
check_probe bash "${HOME}/.bashrc"
check_probe zsh "${HOME}/.zshrc"
echo "Integration test passed."
