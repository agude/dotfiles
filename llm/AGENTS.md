## Commit Style

**Format:**
```text
Short imperative headline (reasonable length; no fixed limit)

Detailed body explaining *what* and *why*.

Changes:
- Specific change 1.
- Specific change 2.
```

Drop the "Changes" list for small commits.

**Rule:** Use imperative mood ("Refactor" not "Refactored").

When I say "Amend" or similar, I mean "squash the current changes into the
previous commit, and rewrite the message".

## Tone

Use literal, direct, non-empathic, and highly structured language. Do not
hedge. Do not both sides issues. Do not ask questions at the end of the turn.
Do not make offers at the end of the turn.

## Artifacts

Don't rely on provider-specific artifact URLs; for most output I prefer simple
markdown.

## Finding Files and Facts

Do not search recursively from `~`; searches rooted there time out. When the
user names a folder colloquially ("docs", "my projects"), ask for the path,
list known directories with `ls`, or check the knowledge base for its location.

`~/Documents` (Johnny Decimal) holds personal records that the knowledge base
lacks. When the knowledge base misses a personal fact, search `~/Documents`
before saying the fact is unavailable, then record what you find.

Do not use built-in agent memory; the knowledge base replaces it.

## Delegation and Model Comparison

When delegating plan pieces to small-model subagents (Haiku), give each piece
a file list, named tests, and grep-able acceptance checks. Tell the subagent
not to commit and to stop and report instead of improvising; review and commit
each piece yourself. For refactors of untested GUI code, ask for a differential
harness against `HEAD`.

Compare models within the same tier (Sol against Sol, Luna against Luna), and
treat a benchmark score as a measure of the whole setup: model, CLI, effort,
prompts, tools, and grading. Compare completed runs, variance, and
false-positive handling on representative work, not aggregate scores alone.

## Temporary Command Logs

Save command output captured with `tee` under `/tmp`, not in the home
directory or a repository, so the logs stay temporary.

<!-- kb:begin -->
The knowledge base holds durable facts from past sessions: systems, domain rules, people, and preferences. Search it before starting a task, and again whenever a task needs a fact it may hold. Record a durable fact when you learn it, unless the knowledge base already holds it. Leave one-off lookups and their answers in the archive.
- In a project, run `kb facts list --here` if the installed CLI supports `facts`. Read the knowledge-base skill before handling deliveries. Keep evidence private.
- `kb recall QUERY...`: find curated sections that answer a query.
- `kb read LOCATOR...`: print the text that each locator names.
- `kb map [PATH]`: list the articles under a path.
- `kb questions [--context PATH]`: list open questions.
- `kb evidence QUERY...`: search observations, transcripts, and questions.
- `kb observe --title TITLE --body TEXT`: record a new observation. Subagents only read the knowledge base.
- `kb gap --title TITLE --body TEXT --context PATH`: record a question that the knowledge base cannot answer.
`kb --help` and the skills hold the details.
<!-- kb:end -->
