#!/usr/bin/env bash
# Copy a Git working tree's tracked and untracked (non-ignored) files, edits
# included, into an existing directory. A tracked file deleted in the
# working tree is skipped. Usage: copy-working-tree.sh SOURCE DESTINATION

set -euo pipefail

source_dir="$1"
destination="$2"

(
    cd "$source_dir"
    git ls-files -z --cached --others --exclude-standard |
        while IFS= read -r -d '' path; do
            if [[ -e "$path" || -L "$path" ]]; then
                printf '%s\0' "$path"
            fi
        done |
        tar --null -T - -cf -
) | tar -C "$destination" -xf -
