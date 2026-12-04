# Warnings, Coverage Configuration, and Log Output

## Filter third-party warnings by origin

When a test framework enables deprecation warnings and installed libraries
flood the output, filter warnings by the file that emitted them, not by
message text.

- Drop a warning only when its path is inside an installed package directory.
  In Ruby, install a `Warning.warn` filter that compares the path against
  `Gem.path`.
- Keep every other warning, including warnings without an identifiable
  source. A real deprecation in project code must still appear.
- Add a test that pins the filter boundary. A filter that matches too much
  hides real warnings without any failure.

Origin filtering needs no update when the offending library is upgraded.

In Ruby, hold the package directories in a memoized method, not a constant.
`test_helper.rb` can load twice in one process under two path spellings, and
a constant assignment then emits `already initialized constant`.

## Check coverage groups after renaming configuration

When replacing deprecated coverage configuration, such as SimpleCov
`add_filter` and `add_group` with `skip` and `group`, check that each group
still matches files. A verbatim rename preserves broken output. Look for
groups that repeat a prefix, where the first group takes every file and the
rest stay empty, and for groups that name directories that no longer exist.

## Silence loggers in tests

A test that runs a logging path but asserts on the return value lets the real
logger write to standard output during the run. Use the project's silent
logger helper; check for an existing one before writing another.

## Python log timestamps

Python's default `%(asctime)s` is not ISO 8601. For ISO 8601 or RFC 3339 log
timestamps, set `datefmt="%Y-%m-%dT%H:%M:%S%z"`.
