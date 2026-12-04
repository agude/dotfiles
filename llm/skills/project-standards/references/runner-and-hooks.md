# Runner recipes and hooks

Read this file when adding, renaming, or reviewing runner recipes or the
pre-commit hook, in a template project or an existing one.

## Recipe names

The standard recipes are a floor; a project adds its own beside them.

| Recipe | Does | Called by |
| --- | --- | --- |
| `type-check` | mypy | `check`, CI |
| `build`, `clean` | where they apply | humans |

The other standard recipes are in `SKILL.md`. Run `check` before pushing;
`release` runs it too.

- `lint` runs `ruff check` and `ruff format --check` together with every other
  read-only check (yamllint, shellcheck, hadolint, actionlint, zizmor). Do not
  add a separate `format-check` recipe: CI would have to call two recipes.
- `format` runs `ruff format` and `ruff check --fix`.
- Use `format`, not `fmt`. Retired names: `fmt` and `lint-fix` (use
  `format`), `format-check` (fold into `lint`), `install` (use `sync`).
- Read-only recipes call `uv run --locked`. Plain `uv run` rewrites a stale
  `uv.lock` instead of failing. Only `lock` and `release` change the lock.
- If a project already uses a standard name for something else, rename its
  recipe (for example, Ansible's syntax check becomes `syntax-check`) so the
  standard name keeps its meaning.
- In an existing `make` project, use the same verbs. Where Ruby tooling
  already owns the base name, as in a Jekyll site, add a `-scripts` suffix:
  `lint-scripts`, `format-scripts`, `test-scripts`.
- After renaming a recipe, search `AGENTS.md`, `README.md`, and design
  documents for the old name, as well as hooks and workflows.

## The hook

The template `.pre-commit-config.yaml` has one local hook:

```yaml
- id: just-lint
  name: just lint
  entry: just lint
  language: system
  pass_filenames: false
  always_run: true
```

- pre-commit stashes unstaged changes, so the hook checks what is committed.
  `always_run` covers commits that touch only configuration.
- A project with a fast suite may call `just check` instead.
- The hook is read-only. On failure, it tells the user to run `just format`.
  Existing Jekyll hooks that fix and restage files, as they already do for
  RuboCop and Prettier, keep doing so.
- `pre-commit`, `actionlint-py`, and `zizmor` are uv dev dependencies.
- In an existing project without the pre-commit framework, commit the hook
  script (for example `bin/pre-commit.sh`) and install it with
  `hooks-install`. Do not leave a hook only in `.git/hooks/`.
- If `hooks-install` refuses because `core.hooksPath` points outside the
  repository, the directory is shared with other repositories. Tell the user;
  the fix it suggests is `git config core.hooksPath .git/hooks`.

## `.gitignore`

A legacy `.gitignore` can contain rules such as `.*`, `bin`, or `CLAUDE.md`
that silently ignore `.python-version`, a committed hook, or agent files.
Run `git check-ignore -v <path>` on each new dotfile or hook script before
trusting it.

## Exceptions

Record a constraint that will not change, such as an interpreter imposed by a
host application, as a deliberate exception in the project's `AGENTS.md`.
Record a rule that is not met yet as an open item with its reason. The
`# project-standards: allow <rule>` comments in older projects are inert.
