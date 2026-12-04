# Planning, Critique, and Commit Structure

Read this file when planning multi-step work, critiquing a change or a
review, deciding when and how to split work into commits, or validating a
dependency or tooling change. The commit message format, including headline
length, comes from the user's global agent instructions; this file covers
what goes into each commit.

## Plan and critique

1. Plan small units with acceptance criteria in a git-ignored `plan.md`.
   For a multi-step project, keep a durable roadmap and derive each
   `plan.md` from it. The roadmap states why each component exists, how the
   components relate, their dependencies, and the order of work.
2. Write a failing test first where it shows the defect or the new behavior.
   Use the `testing` skill for what that test must prove.
3. Implement the unit.
4. Critique the result against the plan. Check for unnecessary complexity,
   unintended behavior changes, lost test coverage, weak tests, and
   unchecked acceptance criteria.
5. Fix the findings. Independent reviews can be combined and reassessed
   together.
6. Do not mark a plan item complete beyond what was verified.

When a plan item is finished, replace its steps in `plan.md` with its status,
its commits, and the decisions actually made. Another session must not follow
obsolete steps. When the plan drops an item, remove it instead of rewriting it
as "nothing to do"; leave a one-line "Not planned" note with the reason so
numbering stays traceable.

## Handle review findings

- Reject a critique item with concrete reasoning when it is incorrect.
- When the user asks for disagreements with a review, report factual
  disagreements only. Keep them separate from disagreements about priority or
  severity.
- Read recent history before changing a deliberate design. A local review
  finding does not justify a project-wide redesign.
- Understand uncommitted work from another session before reverting it.
  Save a patch before discarding changes.

## Commit structure

- Commit each coherent, validated change as soon as it is complete. Do not
  accumulate unrelated changes or wait for a separate request to commit.
- Put one concern in each commit. Keep a migration, behavior fixes, and new
  tests in separate commits. Land a mechanical migration before the behavior
  changes that build on it. Interleaved edits to one file that cannot be
  separated after the fact may share a commit;
  state in the commit body that they should have been separate.
- Squash self-contradicting commits before merging. A feature added and then
  reverted, or a fix to text that a later commit deletes, does not belong in
  permanent history.
- Do not make bookkeeping commits, such as checking off plan items. Fold that
  change into the commit that does the work. Keep plan files untracked.

## Validate dependency and tooling changes

After a dependency update or a linter or tooling change, run the lint and
test commands CI runs plus the project's full relevant test suite. A targeted
local run is not enough when CI uses a newer formatter or different
configuration. Reproduce the current CI result before committing, and claim
in the commit message only the checks that passed.
