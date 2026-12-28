#!/usr/bin/env bash
# Add the T3 Code projects declared by this dotfiles repository.

set -euo pipefail

# The installed command is a link in ~/bin, so locate the repository through
# the link chain. readlink -f is missing from older macOS releases.
script_path="${BASH_SOURCE[0]}"
while [[ -L "$script_path" ]]; do
    link_text="$(readlink "$script_path")"
    case "$link_text" in
        /*) script_path="$link_text" ;;
        *) script_path="$(dirname "$script_path")/${link_text}" ;;
    esac
done
SCRIPT_DIR="$(cd "$(dirname "$script_path")" && pwd -P)"
PROJECT_LIST="${SCRIPT_DIR}/../llm/t3/projects.conf"

if ! command -v t3 >/dev/null 2>&1; then
    echo "Error: the t3 command is required. Open T3 Code once to install it, then run this command again." >&2
    exit 1
fi

if [[ ! -f "$PROJECT_LIST" ]]; then
    echo "Error: T3 Code project list does not exist: $PROJECT_LIST" >&2
    exit 1
fi

while IFS= read -r folder || [[ -n "$folder" ]]; do
    folder="$(printf '%s' "$folder" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"

    [[ -z "$folder" || "$folder" == \#* ]] && continue

    # shellcheck disable=SC2088 # The list holds a literal tilde to expand here.
    case "$folder" in
        "~/"*) folder="${HOME}/${folder#??}" ;;
    esac

    if [[ ! -d "$folder" ]]; then
        echo "Skipping, no such folder: $folder"
        continue
    fi

    # T3 Code treats a link and its target as two projects, and agents record
    # the target as their folder.
    folder="$(cd "$folder" && pwd -P)"

    # `t3 project add` fails for a folder that is already a project, and the
    # CLI has no command that lists projects.
    if output="$(t3 project add "$folder" </dev/null 2>&1)"; then
        echo "Added: $folder"
    elif [[ "$output" == *ProjectAlreadyExistsError* ]]; then
        echo "Already a project: $folder"
    else
        printf 'Error: could not add %s\n%s\n' "$folder" "$output" >&2
        exit 1
    fi
done < "$PROJECT_LIST"
