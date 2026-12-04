# CI and publishing

Read this file when writing or changing a GitHub Actions workflow, a Python
version matrix, the `bash:3.2` container job, or a PyPI release.

## Workflows

- Trigger CI with `on: [push, pull_request]`. Do not narrow it to
  `push: branches: [main]`: the user pushes branches to test them and rarely
  opens a pull request for his own work. The double run on a pull request is
  an accepted cost.
- Build the distribution once and upload `dist/`. The release workflow has a
  build job (`just release-check`, `just build package-check`, upload) and a
  separate publish job. Only the publish job has `environment: pypi` and
  `id-token: write`, and it only downloads the validated artifact and runs
  `pypa/gh-action-pypi-publish`. Do not build and publish in one
  OIDC-privileged job, and do not rebuild at release time.
- Pin every action to a full commit SHA. Do not use a floating major tag:
  `astral-sh/setup-uv` stopped publishing them at v8.0.0, so `@v8` does not
  resolve, and any mutable tag can be force-pushed to malicious code.
- `just lint` runs `zizmor --pedantic`. The pedantic persona also requires a
  workflow `concurrency` limit. In CI, give the lint step `GH_TOKEN` so
  zizmor can run its online audits.
- Before replacing an existing CI setup, check that the old one worked. A
  workflow can call a recipe or a `Makefile` that does not exist, or rely on
  the runner's system `python3` without installing uv.

## `zizmor --pedantic` findings

| Audit | Trigger | Fix |
| --- | --- | --- |
| `template-injection` | `${{ matrix.python-version }}` inside `run:` | Pass it through the step's `env:` and use `"$VAR"`. |
| `undocumented-permissions` | `contents: write` | Add a comment at the end of the **same** line. A comment on the line above does not count. |
| `anonymous-definition` | A job without `name:` | Add `name:`. This renames the GitHub checks, so update branch protection if it names them. |
| `superfluous-actions` | `softprops/action-gh-release` | `run: gh release create "$GITHUB_REF_NAME" <file> --verify-tag --notes ""` with `GH_TOKEN: ${{ github.token }}` and `GH_REPO: ${{ github.repository }}`. |
| `unpinned-tools` | `extractions/setup-just` without `just-version` | Set `just-version`. |
| `unpinned-images` | A container `image:` without a digest | Pin the image with `@sha256:`. |

GitHub-hosted Ubuntu runners include the GitHub CLI, so a workflow step can
call `gh` without installing it. `gh release create` fails if the release
already exists.

## Python matrices

- A matrix entry is a support claim. Before adding a Python version, run the
  suite on it with `uv run --python X.Y pytest`. Native dependencies such as
  ortools and scipy can install on a new CPython and still fail tests.
- When a matrix drops a version or implementation, remove the matching
  `Programming Language :: Python :: ...` classifiers from `pyproject.toml`
  and release a MINOR version.
- Do not add PyPy to a matrix. `uv sync --dev` fails on PyPy 3.10 because a
  transitive mypy dependency builds with PyO3, which requires PyPy 3.11 or
  newer.

## The `bash:3.2` container job

The Bash template tests on Ubuntu (Bash 5), in a `bash:3.2@sha256:...`
container, and on macOS with `echo /bin >> "$GITHUB_PATH"` so that
`/bin/bash` 3.2 comes first. `just test` checks `EXPECT_BASH`, so a leg
cannot run the wrong Bash without failing.

- Run `apk add --no-cache git just` before checkout. Checkout needs git for
  submodules. With `just` installed, the leg calls recipes like every other
  leg.
- Install uv with `astral-sh/setup-uv`, which detects musl. Alpine's packaged
  uv is too old.
- After checkout, add
  `git config --global --add safe.directory "$GITHUB_WORKSPACE"`. The
  container runs as root, `actions/checkout` trusts the workspace only during
  its own step, and later `git` calls fail with "detected dubious ownership".
- `shellcheck-py`, `shfmt-py`, and `actionlint-py` have no musllinux wheels.
  uv builds them from source; `uv sync --locked` and `just lint` work.
- Pass zizmor `.github/workflows .github/dependabot.yml`, not `.`. Given `.`,
  it also audits files inside Git submodules.

## PyPI Trusted Publisher

Register the Trusted Publisher with **Environment** set to `pypi`, matching
`environment: pypi` in the workflow. A blank field allows any environment,
and PyPI emails a warning after each release.

To fix an existing publisher with a blank field:

1. Open `https://pypi.org/manage/project/<name>/settings/publishing/`.
2. Delete the existing Trusted Publisher.
3. Re-create it with the same values and **Environment** set to `pypi`.
