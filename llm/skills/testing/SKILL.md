---
name: testing
description: Standards for what automated tests must prove and how to judge them. Use when writing, reviewing, deleting, or fixing tests, adding a regression test for a bug, testing CI gate scripts, or deciding whether a test guards behavior or only pins structure.
---

# Testing

A test earns its place by failing when behavior that someone depends on
breaks, and by passing when the design improves. Test what the code does and
what CI actually runs. Do not test what the test itself reconstructs.

For names, structure, and comments in test code, and for planning and commit
structure, use the `readable-code` skill.

## What a test must prove

- **Test the code's behavior, not reconstructed constants.** A test that
  rebuilds the production configuration from the same constants the code uses
  proves only that the constants are valid. To test logging setup, mock
  `logging.basicConfig`, run `main()`, and assert on the `format` and
  `datefmt` arguments it received with `assert_called_once_with(...)`.
- **Parse supplied values; do not pin current ones.** Check that
  configuration accepts and correctly parses test input. Do not require the
  shipped configuration to keep one chosen value. For a real configuration
  file, check that it parses and is non-empty without naming its entries.
- **Do not freeze incidental output.** For command-line help, check that the
  command succeeds and the parser is valid. Do not assert argparse wording,
  line wrapping, or the current flag set; they change between Python
  versions. Protocol literals and documented output formats can be asserted
  exactly.
- **Derive boundary inputs from the threshold.** When a limit is
  configurable, compute test inputs from it and exercise both sides of the
  boundary.
- **Delete tests that only exercise the standard library.** A test that
  proves a library behaves as documented covers none of the project's code.
- **Do not assert the buggy output.** A test that encodes a wrong expectation
  defends the bug and rejects the fix. When fixing a bug, check whether
  existing tests assert the broken behavior.

## Assertions that cannot pass vacuously

- A loop such as `for record in caplog.records: assert ...` passes when the
  collection is empty. Assert that the collection is non-empty first, or
  build a concrete record so the assertion always runs.
- A check that passes when there is nothing to check is a defect. Test every
  gate or validator with empty input: a zero-byte file, an empty directory,
  and a search that finds nothing.
- Evaluate tests as a linked suite. A test-owned completeness guard is useful
  when another assertion ties its expected keys to production and the guard
  makes every key get a type or behavior assertion. Do not delete it only
  because that test makes no production call. Keep the chain, or replace it
  with one key-to-type mapping whose keys are checked against production.

## Regression tests

1. Write at least one test that reproduces the reported defect and fails for
   that reason. A failure caused by missing code, such as a module or helper
   that does not exist yet, proves nothing about the defect.
2. Keep cases that already pass as compatibility tests, and label them as
   such. Test-first does not require every new test to fail before the fix.
3. Reintroduce the defect and confirm the test fails. The mutation must
   change behavior: restoring an old helper that behaves like its
   replacement is not a valid mutation.
4. When deleting a test or code, name the test that still protects the
   behavior, break that behavior briefly, and confirm the test fails.

## Permanent tests guard properties, not structure

A permanent test guards a property that hosts, users, or deployment depend on
and that can break silently: an output format (golden files), a contract
between components, portability, a dependency restriction, or a performance
budget. Do not write permanent tests that pin structure, such as import
directions between layers, a documentation table that mirrors the package,
line-count limits, or "this rule is defined once". Those tests fail when the
design improves.

Check a structural rule in code review, or with a one-time commit check: put
the `grep` or `wc` command and its output in the commit message, not in the
suite. Delete a test that only protects a migration when the migration ends.

Ranking is subjective. Do not assert that a query returns a given order,
except trivial cases such as an item containing the query word ranking above
one that does not. Test ranking mechanisms as properties, for example "an
item's score equals its best component's score", and judge ranking quality
with evaluation sets.

## Test what CI runs

- Keep end-to-end tests even when they add no measured coverage; they test
  integration. Do not duplicate end-to-end scenarios as in-process unit tests
  only to raise coverage. Measure coverage inside the end-to-end
  subprocesses instead.
- Test a CI gate script by running the real script as a subprocess against a
  temporary fixture directory. Do not extract its logic to unit-test it.
  Read [ci-gate-scripts.md](references/ci-gate-scripts.md) when testing CI
  scripts or wiring their tests into CI.
- Verify documentation commands through the public command, not by parsing
  source. Check that a source change appears on the next invocation, custom
  documentation tags survive, identifiers containing shell metacharacters
  reach the lookup intact, and the command writes no files into published
  output.

## Graphs and state machines

- Test traversal depth separately from the number of visited nodes. A shared
  visited set detects cycles, but its size is not path depth. Cover exact
  depth boundaries, a cycle, and a branching graph whose first sibling is a
  long dead end. A short dead end can pass while a global visit budget still
  hides a node one hop away on another branch.
- Property-test interacting operations against a small reference model when
  the behavior has a clear correctness rule. Generate operation sequences
  over a small key pool so operations collide, and compare with the model
  after each step. Introduce a known fault to confirm the generator and
  assertions expose it, then revert it. Keep each confirmed fix as a
  standalone regression test. See
  [Property Testing with Agent Swarms](https://recursion.wtf/posts/agents-and-property-tests/).

## Test output and tooling

Read [warnings-and-coverage.md](references/warnings-and-coverage.md) when
third-party warnings flood test output, when changing coverage
configuration, or when tests write log output mid-run.
