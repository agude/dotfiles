# Testing CI Gate Scripts

A CI gate script is mostly filesystem globbing, exit codes, and tool
configuration. Unit tests of extracted helpers do not prove that the script CI
invokes still works. Run the real script.

## Run the script as a subprocess

Run the script against a throwaway fixture directory and set the working
directory on the subprocess, not on the test process:

```ruby
Open3.capture2e(RbConfig.ruby, path, chdir: fixture_dir)   # Ruby script
Open3.capture2e('bash', path, chdir: fixture_dir)          # shell script
```

A subprocess working directory keeps the suite safe to run in parallel and
prevents output from leaking into the repository. The same approach isolates
scripts that load site configuration from the working directory. For example,
`Jekyll.configuration({})` reads `_config.yml` from the working directory, so
a `Dir.mktmpdir` fixture with a minimal `_site/` or `_config.yml` and no
`_plugins/` isolates the script from the real site.

Include empty fixtures. A gate must fail when it finds nothing to check, such
as an empty build directory or a zero-byte page. Pipelines such as
`head -1 file | grep -qv PATTERN` succeed on empty input.

Confirm that error handling is reachable. A `rescue` around a library call
that exits the process itself, instead of raising, is dead code.

## Wire the tests to the workflow

- Mirror the script layout in the test layout the way other tests mirror the
  source, for example `_tests/bin/` for `_bin/`.
- Add a wiring guard test that fails when a gate script has no test file, when
  the workflow never invokes a gate script, or when the workflow names a
  script that does not exist.
- Exempt local-only hooks, such as a pre-commit script that drives Docker and
  the git index, explicitly. Add a test that fails when the exempted file no
  longer exists, so the exemption cannot outlive it.

## Run order and cost

Subprocess tests are slow. Keep them in CI. When iterating locally, skip them
only through an explicit override, such as a `TEST=` variable.

Run the gate tests in a `test` job and the gates themselves in a `build` job
with `needs: test`. A broken checker then fails CI before it can pass a broken
artifact.
