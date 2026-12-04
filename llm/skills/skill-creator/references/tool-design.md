# Designing tools an agent drives

Read this when a skill needs a helper script or command-line tool that an
agent will run, or when a skill's instructions ask the agent to repeat
mechanical steps. These rules extend
[using scripts](skill-creation-using-scripts.md); they apply to any tool built
for an LLM to drive, not only to bundled helpers.

## Build composable primitives

Design small subcommands that each do one job and exchange JSON on stdin and
stdout. Do not build a single command that ingests everything and runs the
whole pipeline. The agent composes primitives to handle cases the tool did
not anticipate, such as corrupt input, a partial fix, or a one-off repair; a
monolith covers only the expected path.

Design the primitive set first. Then list compositions that must work without
new code, for example:

- Recovering from an error partway through a run.
- Dropping one item from a plan before applying it.
- Running a one-off audit.

A convenience command is acceptable only as a thin composition of primitives
that also exist as standalone commands.

## Script mechanical work

If an instruction tells the agent to remember a deterministic action that can
be scripted, move that action into the tool. This includes:

- Operational recovery and retries of transient HTTP failures.
- Audit logging.
- Diff classification and tie-break rules.
- Checklist updates.
- Temporary-file handling.

Reserve the agent for judgment: choosing the correct entity, assessing
quality, selecting among valid options, and approving overwrites. Prefer one
command per decision, with normal paths and logging defaults built in. When a
convenience command composes primitives, the agent runs it; the agent does
not rebuild that composition by hand-editing intermediate JSON.

## Separate decision data from mechanical data

Piping full payloads through the agent wastes context. Split the output into
two channels:

- **Decision data**, such as match statistics, diffs, and mappings, is small
  by construction. The agent reads it in full before any write.
- **Mechanical data**, such as full API responses and library dumps, passes
  from one program to another. Write it to a file in a work directory, print
  a digest of a few lines, and let the next command take the file by
  reference (for example, `--from FILE`). Read the full payload only when the
  digest is ambiguous. Persisted responses also serve as a cache.

## Treat scores as hints

A tool may rank or score candidates. The agent makes the choice; a score
never decides on its own.

## Protect writes

Give every write a dry run and an audit log. Move files by copying, verifying
the copy, and then removing the source; never overwrite an existing
destination.
