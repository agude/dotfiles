# Building a template repository

Read this file when building a template for a new language or changing a
template's `scripts/init`.

## How `init` must behave

- **Template-only files never reach a project.** Mark `scripts/init`, its
  Bats tests, and the Template test workflow `export-ignore` in
  `.gitattributes`, and extract with `git archive`. Do not delete files after
  extraction.
- **All or nothing.** Build the project in a staging directory beside
  `<dest>`, remove it with an `EXIT` trap, and move it into place only after
  every step succeeds. Refuse an existing `<dest>`.
- **Distinctive placeholders.** Use names such as `example_package` and
  `example-command`, not a bare word such as `PACKAGE` that also matches real
  content. After substitution, fail if any case variant of a placeholder
  remains.
- **Marker blocks.** Put optional content between `init:<name>-begin` and
  `init:<name>-end` comments. Always remove `template` blocks. Fail on an
  unknown block name, so an older `init` cannot leave a newer block in place.
- **Submodules.** `git archive` exports a submodule as an empty directory.
  Read each submodule's URL, path, and pinned commit from the template, and
  re-add it at that commit after `git init`.
- Add a Template test workflow that runs weekly and creates and checks a
  project from every `init` variant.

## Portable shell gotchas

- GitHub archive tarballs honor `export-ignore`, because GitHub builds them
  with `git archive`. Commit the `.gitattributes`.
- `git archive` keeps the directory of an export-ignored file. Remove empty
  directories with `find . -mindepth 1 -type d -empty -delete`, which works
  with GNU, BSD, and BusyBox `find`.
- Do not rename the project inside `uv.lock` with `sed`. uv accepts the edited
  lock, but the next lock change re-sorts it into a large diff. Leave
  `uv.lock` out of the substitution and run `uv lock`; existing pins are kept.
- BusyBox `grep` rejects `--exclude` and `--exclude-dir` with exit status 2.
  Treat exit status 1 as "no match" and fail on 2 or higher; do not append
  `|| true`. BusyBox supports `-HhnlLoqvsrRiwFE -m -A -B -C -e -f`.
- Do not use `sed -i`. Write to a temporary file and copy it back with `cat`,
  which keeps the file's mode.
