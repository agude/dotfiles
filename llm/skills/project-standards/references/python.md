# Python projects

Read this file when setting or changing a Python project's packaging,
supported versions, ruff, mypy, coverage, or release recipe.

## Packaging with `uv_build`

- Set `[tool.uv.build-backend] module-name` explicitly, so the distribution
  name can differ from the import name.
- Keep the lower bound of the `uv_build` requirement at a release older than
  the 7-day `exclude-newer` delay, which also filters build requirements. The
  Python template uses `requires = ["uv_build>=0.12,<0.14"]`.
- `uv_build` builds pure Python only and rejects `dynamic = ["version"]`. A
  project with extension modules needs another backend.

## Supported Python versions

- `requires-python` floor = CI matrix floor = oldest CPython that has not
  reached end of life.
- The matrix runs from the floor through the newest release.
- Every uv project has a `.python-version` inside the matrix range.
- Ruff `target-version` and mypy `python_version` track `requires-python`.
- An interpreter imposed from outside, such as the one Calibre ships, sets the
  floor instead. Record that exception in the project's `AGENTS.md`.

## Ruff

The template's configuration, used in every Python project:

```toml
[tool.ruff]
target-version = "py311"   # match requires-python
line-length = 100

[tool.ruff.lint]
select = ["E", "W", "F", "I", "B", "C4", "UP", "SIM", "RET", "RUF", "PTH"]
ignore = ["E501"]          # line length is handled by the formatter
```

- Give every `ignore` entry a comment that says why.
- Pin ruff through `uv.lock`. Where uv does not manage the project, run
  `uvx ruff@X.Y.Z`.
- Ruff 0.16 and newer format Python code fences in Markdown files. Exclude
  `*.md` (`extend-exclude`) where the Markdown is published prose, such as a
  Jekyll site with ruff pointed at the repository root. Lint Markdown where it
  is developer documentation. Also exclude frozen publication artifacts, such
  as notebooks attached to old posts.
- To bump ruff, run `uv lock --upgrade-package ruff`, then `just lint`, one
  repository at a time. Do not write a bump script.

## mypy

- Run mypy in strict mode wherever there is a `src/` package. Script
  collections are exempt.
- With a `src/` layout and no `tests/__init__.py`, mypy resolves test files as
  top-level modules, so `[[tool.mypy.overrides]] module = "tests.*"` matches
  nothing. To make it apply, set `namespace_packages`,
  `explicit_package_bases`, and `mypy_path` together.

## Coverage

Gate packages with `--cov-fail-under`; do not gate script collections. In a
project below 90%, set the gate at the current coverage and add a comment
that 90 is the target.

## Releases

`just release <bump>`:

1. Fails unless the tree is clean, including untracked files.
2. Runs `just check`.
3. Runs `uv version --bump <bump> --frozen`, then `uv lock`.
4. Commits `Release vX.Y.Z` and creates an annotated tag.
5. Never pushes.

The release workflow runs `just release-check`, which fails when the tag does
not match the version in `pyproject.toml`.

Every version bump must relock. `uv.lock` records the root project's version,
so a changed `[project].version` without `uv lock` makes every `--locked`
recipe fail with `The lockfile at uv.lock needs to be updated`. A bespoke bump
recipe must run `uv lock` after the edit.

## Existing projects on hatchling

Older projects use hatchling, with the version in `src/PACKAGE/__init__.py`.
Do not migrate them to `uv_build` unless asked.

- Hatchling's default version pattern does not match an annotated assignment.
  `__version__: str = "5.0.0"` needs an explicit `pattern` in
  `[tool.hatch.version]`.
- uv does not invalidate cached metadata when a source file changes. Add
  `[tool.uv] cache-keys = [{ file = "pyproject.toml" }, { file = "src/PACKAGE/__init__.py" }]`
  so `uv lock` and `uv sync` see a new `__version__`.
- When changing a build backend, run `uv build` before and after and compare
  the file lists of the archives.
