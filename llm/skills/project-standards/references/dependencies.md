# Dependencies and pins

Read this file when configuring Dependabot, bumping a pin that Dependabot
cannot update, raising a uv version requirement, merging Dependabot pull
requests, or pinning tools in a Dockerfile or Ansible role.

## Dependabot

- Use Dependabot only. Ecosystems: `github-actions`, `uv`, and
  `gitsubmodule` where a project has submodules. Group each ecosystem into one
  weekly pull request, with `cooldown: default-days: 7`.
- Do not remove or shorten `exclude-newer` to get a newer release. Wait for
  the release to age.
- A new GitHub repository starts with Dependency graph, Dependabot alerts,
  and Dependabot security updates turned off. Tell the user to turn them on,
  with Grouped security updates, under **Settings → Advanced Security**.
- To rerun an ecosystem: **Insights → Dependency graph → Dependabot → Recent
  update jobs → Check for updates**.
- When a lock update fails with only "The updater encountered one or more
  errors", read the job log (it needs write access to the repository).
  `tool_version_not_supported` means `required-version` excludes
  Dependabot's uv.

## uv versions

- Dependabot's uv updater runs an older uv than development does. Set
  `[tool.uv] required-version` to that version (`>=0.12.18` in both
  templates), and keep the CI lint job on that uv and Python 3.11 to prove
  that Dependabot's environment still works. Raise both only after a
  Dependabot job log shows a newer uv.
- Development needs uv 0.13 or newer, because older releases download only
  pre-releases of CPython 3.15.
- To test an old uv, do not use `uv tool run --from uv==X uv python ...` with a
  custom `UV_PYTHON_INSTALL_DIR`: the parent uv first downloads its own Python
  into that directory. Find the cached child binary with
  `uv tool run --from uv==X which uv` and run it directly.
- In a project with `requires-python >=3.8`, `uv add --dev zizmor` forks the
  lock and writes an old floor. Lint runs on the default Python only, so
  declare `"zizmor>=1.30; python_version >= '3.10'"`.

## Pins Dependabot cannot update

Bump these by hand. Each template's `AGENTS.md` lists them.

- `just-version` on every `extractions/setup-just` step.
- The uv `version` in the CI lint job.
- The `bash:3.2` container image digest.

## Merging Dependabot pull requests

Merge the batch, then run the repository's full test suite once on the merged
`main`. Do not re-read each diff or verify each pull request separately.
Compare the run count and coverage with the last baseline: a materially lower
figure means part of the suite stopped running. If the suite fails, look first
at the diffs of major-version jumps.

## Infrastructure pins

These rules apply to Dockerfiles, Ansible roles, and other personal
infrastructure.

- Software the user wrote, such as an end-user tool installed on a server,
  floats on purpose so a rebuild picks up the latest release. Do not pin it.
  When hadolint DL3013 reports it, add a targeted
  `# hadolint ignore=DL3013` with a comment that gives the reason. Do not
  disable the rule for the whole repository.
- Pin third-party tools that can break silently on rebuild, such as `yq`,
  `just`, and npm CLI tools, to an exact version.
- Pin base images to a major version (`node:22-alpine`, `python:3.13-slim`)
  to receive security patches without breaking changes.
- Install application dependency trees from a lockfile (`npm ci`).
- If upstream publishes versioned binaries at stable URLs for each
  architecture, install them with Ansible `get_url` at a pinned version. If
  upstream publishes only an installer, run that installer; do not
  reimplement its OS and architecture detection.
- Do not add uv to a Dockerfile that installs one pure-Python package; use the
  base image's `pip`. Use uv with a committed lock once the repository has a
  real Python project (`pyproject.toml`, several dependencies, CI tests).
- Do not make personal infrastructure depend on an external service, such as
  a dead-man ping service. The knowledge base records the accepted
  exceptions.
