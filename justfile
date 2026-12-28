set shell := ["bash", "-euo", "pipefail", "-c"]

[private]
default:
    @just --list

# Install dotfiles (flags: --profile NAME, --dry-run, --show).
install *ARGS:
    ./install.sh {{ARGS}}

# Install dotfiles and synchronize editor plugins. Inspection flags (--dry-run,
# --show, --help) only run the installer.
bootstrap *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail
    ./install.sh {{ARGS}}
    for argument in {{ARGS}}; do
        case "$argument" in
            --dry-run|--show|--help|-h) exit 0 ;;
        esac
    done
    ./bin/bootstrap-vim-plugins.sh

# Install the pinned, network-dependent Pi packages.
bootstrap-pi:
    ./bin/bootstrap-pi-packages.sh

# Add the T3 Code projects listed in llm/t3/projects.conf.
bootstrap-t3:
    ./bin/bootstrap-t3-projects.sh

# Copy the Johnny.Decimal skill to Documents (flags: --dry-run, --documents PATH).
# Set XDG_DOCUMENTS_DIR for a path with spaces; just 1.21 cannot quote ARGS.
publish-jd *ARGS:
    uv run --no-project bin/publish-jd.py {{ARGS}}

# Run every static check.
lint: lint-shell lint-zsh lint-data lint-python lint-opencode

# Check tracked Bash and shared shell modules.
lint-shell:
    #!/usr/bin/env bash
    set -euo pipefail
    files=()
    while IFS= read -r file; do
        case "$file" in
            zsh/*|vim/plugged/*) continue ;;
        esac
        files+=("$file")
    done < <(git ls-files '*.sh' '*.bash')
    shellcheck "${files[@]}"

# Parse every tracked Zsh module with Zsh itself.
lint-zsh:
    #!/usr/bin/env bash
    set -euo pipefail
    while IFS= read -r file; do
        zsh -n "$file"
    done < <(git ls-files '*.zsh')

# Validate tracked JSON documents.
lint-data:
    #!/usr/bin/env bash
    set -euo pipefail
    while IFS= read -r file; do
        jq empty "$file"
    done < <(git ls-files '*.json')

# Validate the OpenCode config against the installed OpenCode.
#
# OpenCode's own validator is the only source of truth that cannot drift from
# the binary in use: permission keys differ in shape (bash takes a pattern map,
# webfetch takes a bare action), and a vendored schema would eventually reject
# valid configs. Skipped when OpenCode is not installed, so CI stays green.
lint-opencode CONFIG="llm/opencode/opencode.json":
    #!/usr/bin/env bash
    set -euo pipefail
    binary="$(command -v opencode || true)"
    if [[ -z "$binary" ]] && [[ -x "${HOME}/.opencode/bin/opencode" ]]; then
        binary="${HOME}/.opencode/bin/opencode"
    fi
    if [[ -z "$binary" ]]; then
        echo "lint-opencode: opencode not installed, skipping {{CONFIG}}"
        exit 0
    fi
    config="$(cd "$(dirname '{{CONFIG}}')" && pwd)/$(basename '{{CONFIG}}')"
    root="$(mktemp -d)"
    trap 'rm -rf "$root"' EXIT
    mkdir -p "$root/config/opencode" "$root/project"
    cp "$config" "$root/config/opencode/opencode.json"
    # An empty project directory and a scratch XDG root keep the real user and
    # project configs out of the merge; --pure keeps plugins from loading.
    cd "$root/project"
    if ! XDG_CONFIG_HOME="$root/config" \
         XDG_DATA_HOME="$root/data" \
         XDG_CACHE_HOME="$root/cache" \
         XDG_STATE_HOME="$root/state" \
         "$binary" debug config --pure > /dev/null; then
        echo "lint-opencode: {{CONFIG}} is rejected by opencode $("$binary" --version)" >&2
        exit 1
    fi

# Parse Python without writing bytecode caches.
lint-python:
    git ls-files -z '*.py' | xargs -0 python3 -c 'import ast, pathlib, sys; [ast.parse(pathlib.Path(path).read_text(), filename=path) for path in sys.argv[1:]]'

# Run every test suite.
test: test-shell test-publish-jd test-jd-portable test-pdf test-properties test-install-model test-mutation-runner test-integration

# Run shell-based regression suites.
test-shell:
    bats tests/ llm/skills/johnny-decimal/tests/ llm/skills/skill-creator/tests/

# Verify skill publication and destination protection.
test-publish-jd:
    uv run --no-project tests/test_publish_jd.py -q

# Verify the JD runtime without Bash or Unix utilities.
test-jd-portable:
    uv run --no-project tests/test_jd_portable.py -q
    uv run --no-project tests/test_jd_behavior.py -q

# Run property tests (set HYPOTHESIS_PROFILE=long for a deeper run).
test-properties: test-jd-properties test-publish-properties

# Run Johnny.Decimal path and state-machine properties.
test-jd-properties:
    uv run --no-project tests/test_jd_properties.py

# Run skill-publication properties.
test-publish-properties:
    uv run --no-project tests/test_publish_jd_properties.py

# Run the installer helper tables and state model (BASH_UNDER_TEST selects the Bash).
test-install-model:
    uv run tests/test_install_helpers.py -q
    uv run tests/test_install_model.py -q

# Verify the mutation runner's memory cap.
test-mutation-runner:
    uv run --no-project --python 3.12 tests/test_mutation_runner.py -q

# Run property tests with many more examples.
test-properties-long:
    HYPOTHESIS_PROFILE=long just test-properties

# Mutation-test jd, publish, install or all, gated on recorded dispositions (slow).
test-mutations TARGET="all":
    uv run --python 3.12 tests/mutation/runner.py {{TARGET}}

# Run PDF skill tests.
test-pdf:
    uv run llm/skills/pdf/tests/run.py

# Install a copy of the working tree into a throwaway HOME, then verify that
# the run leaves the checkout untouched.
test-integration:
    tests/integration.sh
    bats tests/integration/

# Run the complete verification gate.
check: lint test
