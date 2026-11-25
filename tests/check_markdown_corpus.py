# /// script
# requires-python = ">=3.10"
# dependencies = []
# ///
"""Check that :MarkdownReflow leaves every post in a blog checkout unchanged.

Usage: check_markdown_corpus.py BLOG_DIR

Reflows each Markdown file under BLOG_DIR/_posts and BLOG_DIR/_books in an
isolated Neovim and prints a unified diff for every file that would change.
Exits 1 when any file changes, so the corpus doubles as a regression gate:
once the posts are clean, any change is a formatter regression or a post that
needs reflowing.
"""

from __future__ import annotations

import difflib
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from markdown_reflow import BUFFER, reflow  # noqa: E402

COLLECTIONS = ("_posts", "_books")


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(__doc__.strip().splitlines()[2], file=sys.stderr)
        return 2
    blog = Path(argv[1])
    files = sorted(path for name in COLLECTIONS for path in (blog / name).rglob("*.md"))
    if not files:
        print(f"check_markdown_corpus: no posts under {blog}", file=sys.stderr)
        return 2
    changed = 0
    for path in files:
        lines = path.read_text(encoding="utf-8").splitlines()
        [result] = reflow(lines, [[BUFFER]])
        if result != lines:
            changed += 1
            relative = str(path.relative_to(blog))
            sys.stdout.writelines(
                line + "\n" for line in difflib.unified_diff(
                    lines, result, relative, relative + " (reflowed)", lineterm=""))
    print(f"check_markdown_corpus: {changed} of {len(files)} files would change", file=sys.stderr)
    return 1 if changed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
