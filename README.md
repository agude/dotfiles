# Dotfiles

Personal Bash, Zsh, Vim/Neovim, Git, desktop, and agent-tool configuration for
Unix-like systems. Installation is profile-driven, local-only, and safe to
repeat.

## Install

Clone the repository at `~/.dotfiles`, then run:

```bash
./install.sh
```

The installer selects `default` on a noninteractive first run and records the
choice in `.active-profile`. Use a different profile or inspect changes with:

```bash
./install.sh --profile work
./install.sh --dry-run
./install.sh --show
```

Profiles in `profiles/` enable groups and override tracked configuration
templates. `default` installs the complete desktop setup. `work` changes the
Claude settings template. `server`, `synology`, and `root` provide reduced
environments.

Normal installation does not contact the network. Network-dependent components
are separate, explicit bootstraps:

```bash
just bootstrap              # install dotfiles and synchronize Vim plugins
just bootstrap-pi           # install pinned Pi packages
just bootstrap-t3           # add the listed T3 Code projects
```

`just bootstrap-pi` installs the sources pinned in `llm/pi/packages.conf` into
Pi's local package directory and updates Pi's mutable settings. It currently
installs `pi-web-access`, which adds web search and page-content tools. Pi
uses the existing Codex login when available; no API key is stored here.

`just bootstrap-t3` adds the folders in `llm/t3/projects.conf` to T3 Code on
this machine. It skips folders that are missing or already projects.

## macOS

The installer supports macOS system Bash 3.2 and Zsh. Ansible owns Homebrew,
packages, and the Homebrew `shellenv` block in `~/.zprofile`; this repository
leaves that file alone. Start a new login shell after provisioning. A Bash
session or a non-login shell also needs to inherit Homebrew's environment
when using Homebrew tools.

Use the same `default` or `work` profile on Mac and Linux. The installer
selects platform-specific paths automatically. Firefox preferences are linked
into existing `*.default-release` profiles under
`~/Library/Application Support/Firefox/Profiles`; launch Firefox once before
installing if you want these preferences deployed.

Installation places the Downloads cleanup plist in `~/Library/LaunchAgents`
but does not load it. Enabling that job clears Downloads at login.
Knowledge-base sync currently has Linux systemd units only. Agent binaries,
editor plugins, and other packages are installed separately from dotfiles.
The optional Bash startup profiler requires Python 3 and uses no GNU utilities.

## Structure

- `links.conf` owns simple target-to-source symlinks.
- `install.sh` owns profile loading, directory initialization, procedural
  linking, manifest cleanup, and backups.
- `shared/sharedrc.d/` contains syntax shared by Bash and Zsh.
- `bash/bashrc.d/` and `zsh/zshrc.d/` contain shell-specific behavior.
- `config/`, `vim/`, and `llm/` contain application configuration.
- `bin/` contains scripts installed into `~/bin` without extensions.

The installer replaces only symlinks that point into this repository. Real
files, directories, and foreign symlinks are moved to timestamped backups.
The manifest cleanup removes only previously managed dotfiles symlinks.

Mutable application state stays local. Git overrides belong in
`~/.gitconfig_local`; Claude overrides belong in
`~/.claude/settings.local.json`; Codex project trust and hook state live in the
real file `~/.codex/agude.config.toml`, initialized once from the tracked
template.

## Verify

Install `just`, ShellCheck, Bats, Zsh, jq, Python, and uv, then run:

```bash
just check
```

This runs all static checks plus the shell and PDF test suites. CI also runs
the shell suite under Bash 3.2 on Linux and macOS and performs installation
smoke tests on both platforms. On macOS, the test dependencies include the
Homebrew formulae `bats-core`, `shellcheck`, `tree`, and `just`.

Repository implementation rules and portability constraints are documented in
[AGENTS.md](AGENTS.md).
