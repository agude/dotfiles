#!/usr/bin/env bash
# shellcheck shell=bash
#
# Dotfiles Installation Script
#
# Phases (sourcing the file defines the Phase 1 helpers and stops):
#   1. Helpers     — utility functions (link, ensure_real_dir, etc.)
#   2. Arguments   — parse --profile / --help
#   3. Validate    — resolve the profile in memory, then validate it, its
#                    groups and the link map; nothing is written before
#                    this phase passes
#   4. Install     — create symlinks and run setup tasks
#   5. Cleanup     — diff old manifest against new, remove stale links,
#                    then persist the manifest and profile
#   6. Summary     — report what changed

# Exit immediately if a command exits with a non-zero status.
set -e
# Treat unset variables as an error when substituting.
set -u

# ============================================================================
# Phase 1: Helpers
# ============================================================================

# Find the absolute path of the dotfiles directory, so the script can be run
# from anywhere.
DOTFILES_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"

# Source the platform detection script to set the PLATFORM variable.
PLATFORM="unknown"
PLATFORM_SCRIPT="${DOTFILES_DIR}/shared/sharedrc.d/000.set_platform.sh"
if [[ -f "${PLATFORM_SCRIPT}" ]]; then
    # shellcheck disable=SC1090
    source "${PLATFORM_SCRIPT}"
fi

# All symlink targets created by link() are recorded here.  After install,
# this array is diffed against the previous manifest to find stale links.
MANAGED_LINKS=()

# Default before helpers that reference it (run() uses $DRY_RUN).
DRY_RUN=false

# Collapse "." and ".." components without touching the filesystem, so a
# dangling link can still be classified. Bash 3.2 compatible.
_normalize_path() {
    local path="$1"
    local part
    local result=""
    local -a parts=()
    local -a kept=()

    IFS='/' read -r -a parts <<< "$path"
    for part in ${parts[@]+"${parts[@]}"}; do
        case "$part" in
            ''|.) ;;
            ..)
                if [[ ${#kept[@]} -gt 0 ]]; then
                    unset "kept[$((${#kept[@]} - 1))]"
                    kept=(${kept[@]+"${kept[@]}"})
                fi
                ;;
            *) kept+=("$part") ;;
        esac
    done
    for part in ${kept[@]+"${kept[@]}"}; do
        result="${result}/${part}"
    done
    printf '%s' "${result:-/}"
}

# A symlink is ours when its target, resolved textually against the link's
# directory, lies inside owner_prefix. A text prefix alone is not enough:
# "$DOTFILES_DIR/../elsewhere" points outside the repository.
_is_owned_symlink() {
    local target="$1"
    local owner_prefix="$2"
    local link_text

    [[ -L "$target" ]] || return 1
    link_text="$(readlink "$target")"
    [[ "$link_text" == /* ]] || link_text="$(dirname "$target")/${link_text}"
    [[ "$(_normalize_path "$link_text")" == "$(_normalize_path "$owner_prefix")/"* ]]
}

_backup_target() {
    local target="$1"
    local backup

    backup="${target}.dotfiles-backup.$(date +%s).$$"

    echo "  -> Backing up: $target -> ${backup}"
    run mv "$target" "$backup"
}

# Ownership-aware link function.
# - If the source doesn't exist, warn and skip (don't create dangling symlinks).
# - If the target is already a correct symlink, skip silently (idempotent).
# - If the target is a symlink we own (points into DOTFILES_DIR), replace it.
# - If the target is anything else (real file, dir, foreign symlink), back it
#   up with an epoch timestamp before linking.
# Core symlink placement.  All link functions funnel through here.
#   $1 = target path (where the symlink is created)
#   $2 = source path (absolute path the symlink points to)
#   $3 = ownership prefix (symlinks pointing under this prefix are "ours"
#        and safe to replace; anything else gets backed up)
_place_link() {
    local target="$1"
    local source_path="$2"
    local owner_prefix="$3"

    # Validate source exists before doing anything
    if [[ ! -e "$source_path" ]]; then
        echo "  -> Warning: source does not exist, skipping: $source_path" >&2
        return 0
    fi

    # Record after validating the source exists — a missing source must not
    # land in the manifest (it would prevent cleanup of the stale entry).
    MANAGED_LINKS+=("$target")

    # Already correct — skip silently
    if [[ -L "$target" ]] && [[ "$(readlink "$target")" == "$source_path" ]]; then
        return
    fi

    # Something exists that isn't what we want
    if [[ -e "$target" || -L "$target" ]]; then
        if _is_owned_symlink "$target" "$owner_prefix"; then
            # Our symlink, wrong target — safe to replace
            echo "  -> Updating: $target"
            run rm "$target"
        else
            _backup_target "$target"
        fi
    fi

    echo "  -> Linking: $source_path -> $target"
    run ln -s "$source_path" "$target"
}

# Create a symlink from target to a repo-relative source path.
link() {
    local target="$1"
    local source="$2" # Source is repo-relative; DOTFILES_DIR is prepended below

    # Reject empty source (e.g. unset profile variable → symlink to repo root).
    if [[ -z "$source" ]]; then
        echo "  -> Error: empty source for target: $target" >&2
        return 1
    fi

    _place_link "$target" "${DOTFILES_DIR}/${source}" "${DOTFILES_DIR}"
}

# Create a real directory, replacing only symlinks owned by this repository.
# This is important when transitioning from "symlink the whole directory"
# to "symlink individual files inside a real directory". Without this guard,
# mkdir -p silently succeeds on symlinks, and subsequent file creation
# ends up in the symlink target (often back in this repo).
ensure_real_dir() {
    local dir="$1"

    if [[ -L "$dir" ]]; then
        if _is_owned_symlink "$dir" "$DOTFILES_DIR"; then
            echo "  -> Replacing managed symlink with directory: $dir"
            run rm "$dir"
        else
            _backup_target "$dir"
        fi
    fi

    run mkdir -p "$dir"
}

# Make the parent of a target a real directory before anything examines the
# target. Through a linked parent, the "target" is a file in the link's
# destination, which this installer must neither compare, migrate nor back
# up. Existing real directories are left alone without a dry-run message.
# In a dry run a linked parent survives this call; callers detect that with
# _parent_is_link and treat the target as absent.
_ensure_real_parent() {
    local parent
    parent="$(dirname "$1")"
    if [[ -d "$parent" && ! -L "$parent" ]]; then
        return 0
    fi
    ensure_real_dir "$parent"
}

_parent_is_link() {
    [[ -L "$(dirname "$1")" ]]
}

# Install a mutable configuration as a local file rather than a repository
# symlink. Existing real files remain under the application's control.
install_local_config() {
    local target="$1"
    local source_path="$2"
    local migration_path

    if [[ ! -f "$source_path" ]]; then
        echo "  -> Warning: config template does not exist, skipping: $source_path" >&2
        return 0
    fi

    _ensure_real_parent "$target"
    if _parent_is_link "$target"; then
        echo "  -> Installing local config: $source_path -> $target"
        run cp "$source_path" "$target"
        run chmod 600 "$target"
        return 0
    fi

    if [[ -L "$target" ]]; then
        if ! _is_owned_symlink "$target" "$DOTFILES_DIR"; then
            echo "  -> Warning: foreign config symlink exists, skipping: $target" >&2
            return 0
        fi
    fi

    # A managed link whose repository file is gone has nothing to migrate;
    # replace it with the current template, as for a missing target.
    if [[ -L "$target" && ! -e "$target" ]]; then
        echo "  -> Replacing dangling managed config symlink: $target"
        run rm "$target"
    fi

    if [[ -L "$target" ]]; then
        migration_path="${target}.dotfiles-migration.$(date +%s).$$"
        echo "  -> Migrating managed config symlink to local file: $target"
        run cp -p "$target" "$migration_path"
        run chmod 600 "$migration_path"
        run mv "$migration_path" "$target"
        return 0
    fi

    if [[ -e "$target" ]]; then
        return 0
    fi

    echo "  -> Installing local config: $source_path -> $target"
    run cp "$source_path" "$target"
    run chmod 600 "$target"
}

# Install a repository file as a regular file, refreshed on every run. Use
# this where the consumer ignores symlinks: Codex loads only regular files
# from ~/.codex/rules/. A differing file or foreign path is backed up first.
install_managed_copy() {
    local target="$1"
    local source_path="$2"

    if [[ ! -f "$source_path" ]]; then
        echo "  -> Warning: source does not exist, skipping: $source_path" >&2
        return 0
    fi

    _ensure_real_parent "$target"
    if _parent_is_link "$target"; then
        # Dry run only: the replaced parent would leave no target behind.
        :
    elif [[ -L "$target" ]]; then
        if _is_owned_symlink "$target" "$DOTFILES_DIR"; then
            echo "  -> Replacing managed symlink with a copy: $target"
            run rm "$target"
        else
            _backup_target "$target"
        fi
    elif [[ -f "$target" ]]; then
        cmp -s "$source_path" "$target" && return 0
        _backup_target "$target"
    elif [[ -e "$target" ]]; then
        _backup_target "$target"
    fi

    echo "  -> Copying: $source_path -> $target"
    run cp "$source_path" "${target}.dotfiles-tmp.$$"
    run chmod 644 "${target}.dotfiles-tmp.$$"
    run mv "${target}.dotfiles-tmp.$$" "$target"
}

# Reject scripts that would map to the same extensionless command name.
validate_script_names() {
    local script_file
    local script_name
    local existing_index
    local -a script_names=()
    local -a script_paths=()

    for script_file in "${DOTFILES_DIR}/bin/"*; do
        [[ -f "$script_file" ]] || continue
        script_name="${script_file##*/}"
        script_name="${script_name%%.*}"

        if [[ ${#script_names[@]} -gt 0 ]]; then
            for existing_index in "${!script_names[@]}"; do
                if [[ "${script_names[$existing_index]}" == "$script_name" ]]; then
                    echo "Error: bin command name collision for '${script_name}':" >&2
                    echo "  ${script_paths[$existing_index]}" >&2
                    echo "  ${script_file}" >&2
                    return 1
                fi
            done
        fi

        script_names+=("$script_name")
        script_paths+=("$script_file")
    done
}

# Check whether an install group is enabled in the active profile.
# Groups are declared in profiles/default.sh (source of truth) and toggled
# by overlay profiles.
install_group() {
    local varname
    varname="INSTALL_$(echo "$1" | tr '[:lower:]' '[:upper:]')"
    [[ "${!varname}" == "true" ]]
}

# Check whether ANY of a comma-separated list of groups is enabled.
# "*" is unconditional (always returns true).
any_group_enabled() {
    local groups="$1"
    [[ "$groups" == "*" ]] && return 0
    local g
    for g in $(echo "$groups" | tr ',' ' '); do
        g="${g#"${g%%[! ]*}"}"; g="${g%"${g##*[! ]}"}"
        [[ -n "$g" ]] && install_group "$g" && return 0
    done
    return 1
}

# Expand only the known set of variables in a string.  This replaces eval,
# which would execute arbitrary code embedded in links.conf or profile vars.
# Add a line here when you introduce a new variable to links.conf.
expand_vars() {
    local s="$1"
    s="${s//\$\{HOME\}/$HOME}"
    s="${s//\$HOME/$HOME}"
    s="${s//\$\{XDG_CONFIG_HOME\}/$XDG_CONFIG_HOME}"
    s="${s//\$\{CLAUDE_SETTINGS_REL\}/$CLAUDE_SETTINGS_REL}"
    s="${s//\$\{CODEX_AGENTS_REL\}/$CODEX_AGENTS_REL}"
    s="${s//\$\{PI_AGENTS_REL\}/$PI_AGENTS_REL}"
    printf '%s' "$s"
}

# Wrap a command so that --dry-run prints instead of executing.
run() {
    if $DRY_RUN; then
        echo "  [dry-run] $*"
    else
        "$@"
    fi
}

# Replace a state file with one line per remaining argument. The content is
# written to a temporary sibling and renamed over the file, so a failed
# write never leaves it truncated.
write_state_file() {
    local path="$1"
    local temporary="${1}.dotfiles-tmp.$$"
    shift
    if [[ $# -gt 0 ]]; then
        printf '%s\n' "$@" > "$temporary"
    else
        : > "$temporary"
    fi
    mv "$temporary" "$path"
}

# Trim leading and trailing whitespace.
trim() {
    local s="$1"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

# Tests source this file for the helpers above; stop before installing.
if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
    return 0
fi

# ============================================================================
# Phase 2: Arguments
# ============================================================================

PROFILES_DIR="${DOTFILES_DIR}/profiles"

usage() {
    echo "Usage: install.sh [--profile NAME] [--dry-run] [--show]"
    echo
    echo "Options:"
    echo "  --profile NAME   Set and persist the active profile"
    echo "  --dry-run        Show what would change without modifying anything"
    echo "  --show           Show active profile and enabled groups, then exit"
    echo "  --help           Show this help message"
    echo
    echo "Available profiles:"
    for p in "${PROFILES_DIR}/"*.sh; do
        [[ -f "$p" ]] || continue
        echo "  - $(basename "$p" .sh)"
    done
}

OVERRIDE_PROFILE=""
SHOW_ONLY=false
while [[ $# -gt 0 ]]; do
    case "$1" in
        --help|-h)
            usage
            exit 0
            ;;
        --dry-run) DRY_RUN=true ;;
        --show) SHOW_ONLY=true ;;
        --profile=*) OVERRIDE_PROFILE="${1#--profile=}" ;;
        --profile)
            if [[ -z "${2:-}" ]]; then
                echo "Error: --profile requires a name (e.g., --profile work)" >&2
                exit 1
            fi
            OVERRIDE_PROFILE="$2"; shift
            ;;
        *)
            echo "Error: Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
    shift
done

# ============================================================================
# Phase 3: Resolve and Validate
# ============================================================================

PROFILE_FILE="${DOTFILES_DIR}/.active-profile"

# Resolve the profile in memory. A chosen profile is saved only after the
# install succeeds (Phase 5), so a run that fails validation leaves the
# previous profile in place. --show never prompts or saves.
SAVE_PROFILE=false
if [[ -n "${OVERRIDE_PROFILE}" ]]; then
    ACTIVE_PROFILE="${OVERRIDE_PROFILE}"
    $SHOW_ONLY || SAVE_PROFILE=true
elif [[ -f "${PROFILE_FILE}" ]]; then
    ACTIVE_PROFILE=""
    read -r ACTIVE_PROFILE < "${PROFILE_FILE}" || true
    if [[ -z "${ACTIVE_PROFILE}" ]]; then
        echo "Error: .active-profile is empty. Delete it and re-run, or use --profile NAME." >&2
        exit 1
    fi
elif $SHOW_ONLY; then
    echo "No active profile saved; showing the 'default' profile."
    ACTIVE_PROFILE="default"
else
    echo "No active profile found. Available profiles:"
    echo
    for p in "${PROFILES_DIR}/"*.sh; do
        [[ -f "$p" ]] || continue
        echo "  - $(basename "$p" .sh)"
    done
    echo
    if [[ -t 0 ]]; then
        read -rp "Enter profile name [default]: " chosen_profile
        ACTIVE_PROFILE="${chosen_profile:-default}"
    else
        echo "  -> Non-interactive session detected, using 'default' profile."
        ACTIVE_PROFILE="default"
    fi
    SAVE_PROFILE=true
fi

if [[ ! -f "${PROFILES_DIR}/${ACTIVE_PROFILE}.sh" ]]; then
    echo "Error: Profile '${ACTIVE_PROFILE}' not found in ${PROFILES_DIR}/" >&2
    exit 1
fi

# Always source default first, then layer the chosen profile on top.
echo "› Active profile: ${ACTIVE_PROFILE} (change with --profile NAME)"
# shellcheck disable=SC1091
source "${PROFILES_DIR}/default.sh"
if [[ "${ACTIVE_PROFILE}" != "default" ]]; then
    # shellcheck disable=SC1090
    source "${PROFILES_DIR}/${ACTIVE_PROFILE}.sh"
fi

# Source XDG base-directory declarations for XDG_CONFIG_HOME and friends.
# The declaration module is side-effect-free; directory creation happens
# explicitly in the install phase below.
# shellcheck disable=SC1091
source "${DOTFILES_DIR}/shared/sharedrc.d/001.xdg_base_directory.sh"

# Derive the known-groups list once from default.sh (the source of truth).
# Reused by group validation, links.conf validation, and --show.
KNOWN_GROUPS=$(sed -n 's/^INSTALL_\([A-Z_]*\)=.*/\1/p' "${PROFILES_DIR}/default.sh" | tr '[:upper:]' '[:lower:]')

# Validate install-group variables are well-formed.
_known_groups=$KNOWN_GROUPS
_group_errors=0
for _g in $_known_groups; do
    _vn="INSTALL_$(echo "$_g" | tr '[:lower:]' '[:upper:]')"
    case "${!_vn:-}" in
        true|false) ;;
        "")
            echo "Error: ${_vn} not set after sourcing profile '${ACTIVE_PROFILE}'." >&2
            _group_errors=1
            ;;
        *)
            echo "Error: ${_vn}='${!_vn}' — must be 'true' or 'false'." >&2
            _group_errors=1
            ;;
    esac
done
[[ $_group_errors -eq 0 ]] || exit 1
unset _g _vn _known_groups _group_errors

# Parse links.conf once. Each enabled row is validated and recorded in the
# LINK_* arrays (expanded target, repo-relative source, line number); the
# install phase reads only these arrays. A final row without a newline is
# still a row. Rows are rejected when they lack exactly three non-empty
# fields, name an unknown group (catches typos like "shel"), expand to an
# empty source, or share a destination with an earlier enabled row.
LINKS_FILE="${DOTFILES_DIR}/links.conf"
LINK_TARGETS=()
LINK_SOURCES=()
LINK_LINES=()
LINK_KEYS=()
if [[ -f "$LINKS_FILE" ]]; then
    _known_groups=$KNOWN_GROUPS
    _link_errors=0
    _lineno=0
    while IFS= read -r _line || [[ -n "$_line" ]]; do
        _lineno=$((_lineno + 1))
        _trimmed="$(trim "$_line")"
        [[ -z "$_trimmed" || "$_trimmed" == "#"* ]] && continue
        _pipes="${_line//[^|]/}"
        IFS='|' read -r _target _source _groups <<< "$_line"
        _target="$(trim "$_target")"
        _source="$(trim "$_source")"
        _groups="$(trim "${_groups:-}")"
        if [[ ${#_pipes} -ne 2 || -z "$_target" || -z "$_source" || -z "$_groups" ]]; then
            echo "Error: links.conf:${_lineno}: expected 'target | source | groups'" >&2
            _link_errors=1
            continue
        fi
        if [[ "$_groups" != "*" ]]; then
            _row_valid=true
            for _g in $(echo "$_groups" | tr ',' ' '); do
                _match=false
                for _k in $_known_groups; do
                    [[ "$_g" == "$_k" ]] && { _match=true; break; }
                done
                if ! $_match; then
                    echo "Error: links.conf:${_lineno}: unknown group '${_g}' (known: ${_known_groups//$'\n'/, })" >&2
                    _link_errors=1
                    _row_valid=false
                fi
            done
            $_row_valid || continue
        fi
        any_group_enabled "$_groups" || continue
        _target="$(expand_vars "$_target")"
        _source="$(expand_vars "$_source")"
        if [[ -z "$_source" ]]; then
            echo "Error: links.conf:${_lineno}: source expands to an empty path" >&2
            _link_errors=1
            continue
        fi
        _key="$(_normalize_path "$_target")"
        _duplicate=false
        if [[ ${#LINK_KEYS[@]} -gt 0 ]]; then
            for _i in "${!LINK_KEYS[@]}"; do
                if [[ "${LINK_KEYS[$_i]}" == "$_key" ]]; then
                    echo "Error: links.conf:${_lineno}: duplicate destination ${_target} (also line ${LINK_LINES[$_i]})" >&2
                    _link_errors=1
                    _duplicate=true
                    break
                fi
            done
        fi
        $_duplicate && continue
        LINK_TARGETS+=("$_target")
        LINK_SOURCES+=("$_source")
        LINK_LINES+=("$_lineno")
        LINK_KEYS+=("$_key")
    done < "$LINKS_FILE"
    [[ $_link_errors -eq 0 ]] || exit 1
    unset _line _trimmed _pipes _target _source _groups _g _k _match _row_valid \
          _key _duplicate _i _lineno _known_groups _link_errors
fi

# --show: print profile state and exit.
if $SHOW_ONLY; then
    echo
    echo "Profile: ${ACTIVE_PROFILE}"
    echo "Groups:"
    for _g in $KNOWN_GROUPS; do
        if install_group "$_g"; then
            echo "  + ${_g}"
        else
            echo "  - ${_g}  (disabled)"
        fi
    done
    unset _g
    exit 0
fi

# ============================================================================
# Phase 4: Install
# ============================================================================

# Validate procedural inputs before the link map makes any changes.
if install_group scripts; then
    validate_script_names
fi

# --- 4a. Declarative links from links.conf ---

echo "› Processing link map..."
if [[ ${#LINK_TARGETS[@]} -gt 0 ]]; then
    for _i in "${!LINK_TARGETS[@]}"; do
        target="${LINK_TARGETS[$_i]}"
        source="${LINK_SOURCES[$_i]}"
        # A row with an absent source is skipped before its parent is
        # touched; otherwise a linked parent would be moved aside for nothing.
        if [[ ! -e "${DOTFILES_DIR}/${source}" ]]; then
            echo "  -> Warning: source does not exist, skipping: ${DOTFILES_DIR}/${source}" >&2
            continue
        fi
        # Ensure parent directory exists as a real directory (not a symlink).
        # The guard inside skips a parent that is already a real directory
        # (avoids calling ensure_real_dir on $HOME, which would destroy a
        # symlinked home).
        _ensure_real_parent "$target"
        link "$target" "$source"
    done
    unset _i
fi

# --- 4b. Procedural installs (glob loops, runtime setup) ---

if install_group shell; then
    echo "› Initializing application directories..."
    ensure_real_dir "${XDG_CONFIG_HOME}/jupyter"
    ensure_real_dir "${XDG_CONFIG_HOME}/gimp"
    ensure_real_dir "${XDG_CONFIG_HOME}/gnupg"
    run chmod 700 "${XDG_CONFIG_HOME}/gnupg"
fi

if install_group scripts; then
    echo "› Setting up executable scripts in ~/bin..."
    ensure_real_dir "${HOME}/bin"
    for full_path in "$DOTFILES_DIR/bin/"*; do
        [[ -f "$full_path" ]] || continue
        script_file=${full_path##*/}
        script_name=${script_file%%.*}
        link "${HOME}/bin/${script_name}" "bin/${script_file}"
    done
fi

if install_group llm; then
    echo "› Setting up LLM tool configurations..."

    # Johnny.Decimal owns this local mutable config. Seed it once from the
    # portable template; preserve later edits made by the user or tools.
    install_local_config "${XDG_CONFIG_HOME}/johnnydecimal/config.json" \
        "${DOTFILES_DIR}/llm/johnnydecimal/config.json"

    # Claude custom commands (individual symlinks so external commands coexist).
    COMMANDS_DIR="${HOME}/.claude/commands"
    ensure_real_dir "$COMMANDS_DIR"
    for cmd_file in "$DOTFILES_DIR/llm/claude/commands/"*.md; do
        [ -f "$cmd_file" ] || continue
        cmd_name=$(basename "$cmd_file")
        [[ "$cmd_name" == "README.md" ]] && continue
        link "${COMMANDS_DIR}/${cmd_name}" "llm/claude/commands/${cmd_name}"
    done

    # Shared Agent Skills (individual symlinks so external skills coexist).
    SKILLS_DIR="${HOME}/.claude/skills"
    ensure_real_dir "$SKILLS_DIR"
    for skill_dir in "$DOTFILES_DIR/llm/skills/"*/; do
        [ -d "$skill_dir" ] || continue
        skill_name=$(basename "$skill_dir")
        link "${SKILLS_DIR}/${skill_name}" "llm/skills/${skill_name}"
    done

    # Cross-harness skills. Codex, Pi, and OpenCode all discover
    # ~/.agents/skills natively; Claude Code does not and keeps its own
    # directory below.
    AGENTS_SKILLS_DIR="${HOME}/.agents/skills"
    ensure_real_dir "$AGENTS_SKILLS_DIR"
    for skill_dir in "$DOTFILES_DIR/llm/skills/"*/; do
        [ -d "$skill_dir" ] || continue
        skill_name=$(basename "$skill_dir")
        link "${AGENTS_SKILLS_DIR}/${skill_name}" "llm/skills/${skill_name}"
    done

    # Codex syntax themes — individual symlinks so Codex-owned files coexist.
    CODEX_THEMES_DIR="${HOME}/.codex/themes"
    ensure_real_dir "$CODEX_THEMES_DIR"
    for theme_file in "$DOTFILES_DIR/llm/codex/themes/"*.tmTheme; do
        [ -f "$theme_file" ] || continue
        theme_name=$(basename "$theme_file")
        link "${CODEX_THEMES_DIR}/${theme_name}" "llm/codex/themes/${theme_name}"
    done

    # Codex skips symlinked rules files, so the kb rules are copied.
    install_managed_copy "${HOME}/.codex/rules/kb.rules" \
        "${DOTFILES_DIR}/llm/codex/rules/kb.rules"

    # Codex writes trust and hook state into the selected profile.
    install_local_config "${HOME}/.codex/agude.config.toml" \
        "${DOTFILES_DIR}/llm/codex/agude.config.toml"

    # Pi writes auth, trust decisions, and /settings changes into its agent
    # directory; the settings file is initialized once from the template.
    install_local_config "${HOME}/.pi/agent/settings.json" \
        "${DOTFILES_DIR}/llm/pi/settings.json"
    install_local_config "${HOME}/.pi/agent/models.json" \
        "${DOTFILES_DIR}/llm/pi/models.json"

    # Pi extensions.
    PI_EXTENSIONS_DIR="${HOME}/.pi/agent/extensions"
    ensure_real_dir "$PI_EXTENSIONS_DIR"
    for ext_file in "$DOTFILES_DIR/llm/pi/extensions/"*.ts; do
        [ -f "$ext_file" ] || continue
        ext_name=${ext_file##*/}
        link "${PI_EXTENSIONS_DIR}/${ext_name}" "llm/pi/extensions/${ext_name}"
    done

    # Johnny Decimal scripts into ~/bin (needs scripts group too).
    if install_group scripts; then
        ensure_real_dir "${HOME}/bin/johnny-decimal"
        for script in "$DOTFILES_DIR/llm/skills/johnny-decimal/scripts/"*.sh; do
            script_basename=$(basename "$script")
            [[ "$script_basename" == "jd-lib.sh" ]] && continue
            script_name="${script_basename%.sh}"
            link "${HOME}/bin/johnny-decimal/${script_name}" "llm/skills/johnny-decimal/scripts/${script_basename}"
        done
    fi

    # The knowledge base sync units belong to the llm group, not cleanup, so
    # headless hosts that run agents (the server profile) get them too.
    if [[ "${PLATFORM}" == "linux" ]] && command -v systemctl &> /dev/null; then
        SYSTEMD_USER_DIR="${XDG_CONFIG_HOME}/systemd/user"
        ensure_real_dir "${SYSTEMD_USER_DIR}"
        link "${SYSTEMD_USER_DIR}/kb-sync.service" \
             "contrib/systemd/kb-sync.service"
        echo "  -> Deployed kb-sync.service"
        link "${SYSTEMD_USER_DIR}/kb-sync.timer" \
             "contrib/systemd/kb-sync.timer"
        echo "  -> Deployed kb-sync.timer"
    fi
fi

# Install git pre-commit hook for the dotfiles repo itself.
if [[ -d "${DOTFILES_DIR}/.git" ]]; then
    run mkdir -p "${DOTFILES_DIR}/.git/hooks"
    link "${DOTFILES_DIR}/.git/hooks/pre-commit" "bin/pre-commit.sh"
fi

if install_group gui; then
    echo "› Configuring XDG User Directories..."
    if command -v xdg-user-dirs-update &> /dev/null; then
        # Create directories before setting them: the login autostart resets
        # any mapping whose directory is missing to $HOME.
        run mkdir -p "${HOME}/Desktop" "${HOME}/Documents" "${HOME}/Downloads" \
                     "${HOME}/Music" "${HOME}/Pictures" "${HOME}/Videos" \
                     "${HOME}/Templates" "${HOME}/Public"
        run xdg-user-dirs-update --set DESKTOP "${HOME}/Desktop"
        run xdg-user-dirs-update --set DOCUMENTS "${HOME}/Documents"
        run xdg-user-dirs-update --set DOWNLOAD "${HOME}/Downloads"
        run xdg-user-dirs-update --set MUSIC "${HOME}/Music"
        run xdg-user-dirs-update --set PICTURES "${HOME}/Pictures"
        run xdg-user-dirs-update --set VIDEOS "${HOME}/Videos"
    else
        echo "  -> Skipping: xdg-user-dirs-update command not found."
    fi
fi

if install_group gui; then
    # macOS app bundles need not expose a firefox command on PATH. An existing
    # profile is enough to deploy preferences; never create a browser profile.
    FF_PROFILES_ROOT=""
    if [[ "${PLATFORM}" == "mac" ]]; then
        FF_PROFILES_ROOT="${HOME}/Library/Application Support/Firefox/Profiles"
    elif [[ "${PLATFORM}" == "linux" ]] && command -v firefox &> /dev/null; then
        FF_PROFILES_ROOT="${HOME}/.mozilla/firefox"
    fi
    if [[ -n "$FF_PROFILES_ROOT" ]]; then
        echo "› Deploying Firefox user.js..."
        FF_PROFILE_FOUND=false
        for FF_PROFILE_DIR in "${FF_PROFILES_ROOT}/"*.default-release; do
            [[ -d "${FF_PROFILE_DIR}" ]] || continue
            FF_PROFILE_FOUND=true
            link "${FF_PROFILE_DIR}/user.js" "config/firefox/user.js"
            echo "  -> Deployed user.js to ${FF_PROFILE_DIR}"
        done
        if ! $FF_PROFILE_FOUND; then
            echo "  -> Skipping: no Firefox profile found."
        fi
        unset FF_PROFILE_DIR FF_PROFILE_FOUND
    fi
    unset FF_PROFILES_ROOT
fi

if install_group cleanup; then
    echo "› Deploying cleanup service files..."
    if [[ "${PLATFORM}" == "linux" ]]; then
        if command -v systemctl &> /dev/null; then
            SYSTEMD_USER_DIR="${XDG_CONFIG_HOME}/systemd/user"
            ensure_real_dir "${SYSTEMD_USER_DIR}"
            link "${SYSTEMD_USER_DIR}/empty-downloads.service" \
                 "config/systemd/user/empty-downloads.service"
            echo "  -> Deployed empty-downloads.service"
            echo "  -> Enable with: systemctl --user enable --now empty-downloads.service"
            link "${SYSTEMD_USER_DIR}/firefox-quit.service" \
                 "config/systemd/user/firefox-quit.service"
            echo "  -> Deployed firefox-quit.service"
            echo "  -> Enable with: systemctl --user enable --now firefox-quit.service"
        fi
    elif [[ "${PLATFORM}" == "mac" ]]; then
        if command -v launchctl &> /dev/null; then
            LAUNCHD_DIR="${HOME}/Library/LaunchAgents"
            PLIST_FILE="${LAUNCHD_DIR}/com.user.empty-downloads.plist"
            ensure_real_dir "${LAUNCHD_DIR}"
            link "${PLIST_FILE}" "config/launchd/com.user.empty-downloads.plist"
            echo "  -> Enable with: launchctl load ${PLIST_FILE}"
        fi
    fi
fi

# ============================================================================
# Phase 5: Cleanup (manifest diff)
# ============================================================================

MANIFEST_FILE="${DOTFILES_DIR}/.link-manifest"
REMOVED_LINKS=()

# Read the previous run's manifest (if any).
OLD_MANIFEST=()
if [[ -f "$MANIFEST_FILE" ]]; then
    while IFS= read -r _line; do
        OLD_MANIFEST+=("$_line")
    done < "$MANIFEST_FILE"
    unset _line
fi

# Diff: anything in the old manifest but not in MANAGED_LINKS is stale.
if [[ ${#OLD_MANIFEST[@]} -gt 0 ]]; then
    for old in "${OLD_MANIFEST[@]}"; do
        _found=false
        if [[ ${#MANAGED_LINKS[@]} -gt 0 ]]; then
            for new in "${MANAGED_LINKS[@]}"; do
                [[ "$old" == "$new" ]] && { _found=true; break; }
            done
        fi
        if ! $_found; then
            # Safety: only remove if it's still a symlink pointing into our repo
            if _is_owned_symlink "$old" "$DOTFILES_DIR"; then
                if [[ ${#REMOVED_LINKS[@]} -eq 0 ]]; then
                    echo "› Cleaning up stale symlinks..."
                fi
                REMOVED_LINKS+=("$old")
                run rm "$old"
            fi
        fi
    done
    unset _found
fi

# Persist state for the next run only after the install has succeeded.
if $DRY_RUN; then
    if $SAVE_PROFILE; then
        echo "  [dry-run] Would save profile '${ACTIVE_PROFILE}' to .active-profile"
    fi
else
    write_state_file "$MANIFEST_FILE" ${MANAGED_LINKS[@]+"${MANAGED_LINKS[@]}"}
    if $SAVE_PROFILE; then
        write_state_file "$PROFILE_FILE" "$ACTIVE_PROFILE"
        echo "  -> Saved profile '${ACTIVE_PROFILE}' to .active-profile"
    fi
fi

# ============================================================================
# Phase 6: Summary
# ============================================================================

if [[ ${#REMOVED_LINKS[@]} -gt 0 ]]; then
    echo
    if $DRY_RUN; then
        echo "› Cleanup summary (would remove):"
    else
        echo "› Cleanup summary:"
    fi
    for removed in "${REMOVED_LINKS[@]}"; do
        echo "  ${removed}"
    done
fi

echo
if $DRY_RUN; then
    echo "✓ Dry run complete — no changes were made."
else
    echo "✓ Dotfiles installation complete!"
    echo "Note: Some changes may require a new shell session or a full logout/login to take effect."
fi
