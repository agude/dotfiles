# /// script
# requires-python = ">=3.10"
# dependencies = [
#     "hypothesis==6.170.14",
#     "markdown-it-py==4.3.0",
#     "mdit-py-plugins==0.7.0",
# ]
# ///
"""Property tests for the Vim Markdown formatter (vim/autoload/markdown_format.vim).

Documents are generated as blocks of atomic units: words, link-label pieces,
code spans, inline Liquid, and "hazard" units that would open a new Markdown
block if a line started with them. The expected output is computed here, from
the specification rather than from the Vim code:

- A targeted reflow (gq) wraps the paragraph greedily at textwidth, never
  starting a line with a hazard; when a hazard would overflow, the previous
  unit moves down with it.
- A whole-buffer reflow (:MarkdownReflow) keeps a paragraph that is already
  that greedy wrap at some width from textwidth to textwidth + slack, and
  otherwise rewraps it at textwidth.
- Everything that is not prose is left byte-for-byte unchanged.

Independently of that specification, the reflowed document must render to the
same HTML as the original, so no line break can create or destroy a block.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
import re
import string
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import hypothesis_profiles  # noqa: E402,F401
from hypothesis import given, note, strategies as st  # noqa: E402
from markdown_it import MarkdownIt  # noqa: E402
from mdit_py_plugins.dollarmath import dollarmath_plugin  # noqa: E402
from mdit_py_plugins.footnote import footnote_plugin  # noqa: E402

import markdown_reflow  # noqa: E402
from markdown_reflow import BUFFER, reflow  # noqa: E402

DEFAULT_SLACK = 2

# Units that open a block (list, heading, rule, setext underline, quote,
# table, math, fence, Liquid block, kramdown IAL or end-of-block marker,
# definition) when they start a line.
HAZARDS = (
    "-", "+", "*", "1.", "7)", "1999.", "#", "###", ">", "|", "$$x$$",
    ":", "^", "---", "===", "***", "~~~", "{:", "{% if x %}",
)


# ---------------------------------------------------------------------------
# Specification


def is_hazard(unit: str) -> bool:
    return unit in HAZARDS


def greedy_wrap(units: list[str], first_prefix: str, next_prefix: str, width: int) -> list[str]:
    lines: list[str] = []
    prefix = first_prefix
    current = [units[0]]
    for unit in units[1:]:
        if len(prefix + " ".join(current + [unit])) <= width:
            current.append(unit)
        elif not is_hazard(unit):
            lines.append(prefix + " ".join(current))
            prefix = next_prefix
            current = [unit]
        elif len(current) > 1 and not is_hazard(current[-1]):
            carried = current.pop()
            lines.append(prefix + " ".join(current))
            prefix = next_prefix
            current = [carried, unit]
        else:
            current.append(unit)
    lines.append(prefix + " ".join(current))
    return lines


def whole_buffer_wrap(block: "Prose", width: int, slack: int) -> list[str]:
    for candidate in range(width, width + slack + 1):
        if greedy_wrap(block.units, block.first_prefix, block.next_prefix, candidate) == block.lines:
            return block.lines
    return greedy_wrap(block.units, block.first_prefix, block.next_prefix, width)


_RENDERER = (
    MarkdownIt("commonmark")
    .use(footnote_plugin)
    .use(dollarmath_plugin, double_inline=True)
)


def render(lines: list[str]) -> str:
    return re.sub(r"\s+", " ", _RENDERER.render("\n".join(lines) + "\n")).strip()


# ---------------------------------------------------------------------------
# Documents


@dataclass
class Prose:
    units: list[str]
    first_prefix: str
    next_prefix: str
    lines: list[str] = field(default_factory=list)


@dataclass
class Verbatim:
    lines: list[str]


@dataclass
class Document:
    blocks: list[Prose | Verbatim]

    @property
    def lines(self) -> list[str]:
        out: list[str] = []
        for block in self.blocks:
            if out:
                out.append("")
            out.extend(block.lines)
        return out

    def expected(self, transform) -> list[str]:
        out: list[str] = []
        for block in self.blocks:
            if out:
                out.append("")
            out.extend(transform(block) if isinstance(block, Prose) else block.lines)
        return out

    def prose_spans(self) -> list[tuple[int, Prose]]:
        """Return (first line number, block) for each prose block."""
        spans = []
        line = 1
        for block in self.blocks:
            if isinstance(block, Prose):
                spans.append((line, block))
            line += len(block.lines) + 1
        return spans


letters = st.text(alphabet=string.ascii_lowercase, min_size=1, max_size=10)
plain_words = st.builds(
    lambda word, mark: word + mark, letters, st.sampled_from(["", "", "", ",", ".", ";", "!", "?"]))
urls = st.builds(
    lambda path: "https://example.com/" + path,
    st.text(alphabet=string.ascii_lowercase + "/_-", max_size=50))


@st.composite
def links(draw) -> list[str]:
    label = draw(st.lists(plain_words, min_size=1, max_size=4))
    target = draw(st.one_of(
        urls.map(lambda url: f"({url})"),
        st.builds(lambda url, title: f'({url} "{title}")', urls,
                  st.lists(letters, min_size=1, max_size=3).map(" ".join)),
        st.sampled_from(["[ref]", "[]"]),
    ))
    image = draw(st.booleans())
    pieces = label[:]
    pieces[0] = ("[![" if image else "[") + pieces[0]
    pieces[-1] += ("][img]]" if image else "]") + target
    return pieces


def _single(strategy):
    return strategy.map(lambda unit: [unit])


code_spans = st.lists(letters, min_size=1, max_size=3).map(lambda words: "`" + "  ".join(words) + "`")
liquid_tags = st.one_of(
    st.lists(letters, min_size=1, max_size=3).map(
        lambda words: '{% book_link "' + " ".join(words).title() + '" %}'),
    letters.map(lambda word: "{{ " + word + " }}"),
)
emphasis = st.lists(letters, min_size=2, max_size=3).map(
    lambda words: ["*" + words[0]] + words[1:-1] + [words[-1] + "*"])

later_units = st.one_of(
    _single(plain_words), _single(plain_words), _single(plain_words), _single(plain_words),
    links(), _single(code_spans), _single(liquid_tags), emphasis,
    _single(st.sampled_from(HAZARDS)),
)


@st.composite
def unit_lists(draw) -> list[str]:
    units = [draw(plain_words)]
    for group in draw(st.lists(later_units, max_size=25)):
        units.extend(group)
    return units


@st.composite
def authored(draw, units: list[str], first_prefix: str, next_prefix: str, width: int) -> list[str]:
    """Lay out units the way a person might have left them."""
    mode = draw(st.sampled_from(["joined", "greedy", "greedy", "ragged"]))
    if mode == "joined":
        return [first_prefix + " ".join(units)]
    layout_width = draw(st.integers(max(10, width - 10), width + DEFAULT_SLACK + 3))
    lines = greedy_wrap(units, first_prefix, next_prefix, layout_width)
    if mode == "greedy":
        return lines
    # Move one line's last unit down to the next line, as an edit would.
    rows = []
    for index, line in enumerate(lines):
        prefix = first_prefix if index == 0 else next_prefix
        rows.append(line[len(prefix):].split(" ") if line[len(prefix):] else [])
    rows = [_rejoin(row, units) for row in rows]
    movable = [i for i in range(len(rows) - 1) if len(rows[i]) > 1 and not is_hazard(rows[i][-1])]
    if not movable:
        return lines
    index = draw(st.sampled_from(movable))
    rows[index + 1].insert(0, rows[index].pop())
    return [(first_prefix if i == 0 else next_prefix) + " ".join(row) for i, row in enumerate(rows)]


def _rejoin(pieces: list[str], units: list[str]) -> list[str]:
    """Regroup space-split text into units (code spans and tags contain spaces)."""
    known = set(units)
    out: list[str] = []
    buffer = ""
    for piece in pieces:
        buffer = piece if not buffer else buffer + " " + piece
        if buffer in known:
            out.append(buffer)
            buffer = ""
    if buffer:
        out.append(buffer)
    return out


CONTAINERS = [("", ""), ("", ""), ("- ", "  "), ("* ", "  "), ("1. ", "   "), ("> ", "> ")]


@st.composite
def prose_blocks(draw, width: int, footnote: str | None = None) -> Prose:
    if footnote:
        first_prefix, next_prefix = f"[^{footnote}]: ", "    "
    else:
        first_prefix, next_prefix = draw(st.sampled_from(CONTAINERS))
    units = draw(unit_lists())
    block = Prose(units, first_prefix, next_prefix)
    block.lines = draw(authored(units, first_prefix, next_prefix, width))
    return block


long_text = st.lists(st.one_of(letters, st.sampled_from(HAZARDS)), min_size=1, max_size=20).map(" ".join)
verbatim_blocks = st.one_of(
    st.lists(long_text, min_size=1, max_size=3).map(lambda body: Verbatim(["```text", *body, "```"])),
    long_text.map(lambda text: Verbatim(["{% capture note %}", text, "{% endcapture %}"])),
    st.lists(letters, min_size=1, max_size=6).map(lambda words: Verbatim(["## " + " ".join(words)])),
    urls.map(lambda url: Verbatim([f"[ref]: {url}", "[img]: https://example.com/image.png"])),
)


@st.composite
def documents(draw, width: int) -> Document:
    blocks: list[Prose | Verbatim] = []
    if draw(st.booleans()):
        blocks.append(Verbatim(["---", "title: " + draw(long_text), "---"]))
    footnotes = []
    for _ in range(draw(st.integers(1, 5))):
        kind = draw(st.sampled_from(["prose", "prose", "verbatim", "footnote"]))
        if kind == "prose":
            blocks.append(draw(prose_blocks(width)))
        elif kind == "verbatim":
            blocks.append(draw(verbatim_blocks))
        else:
            label = f"n{len(footnotes)}"
            footnotes.append(label)
            blocks.append(draw(prose_blocks(width, footnote=label)))
    if not any(isinstance(block, Prose) for block in blocks):
        blocks.append(draw(prose_blocks(width)))
    if footnotes:
        # Unreferenced footnotes are not rendered, so cite each one.
        units = ["Notes"] + [f"[^{label}]" for label in footnotes]
        blocks.append(Prose(units, "", "", [" ".join(units)]))
    return Document(blocks)


@st.composite
def cases(draw):
    width = draw(st.integers(20, 100))
    slack = draw(st.sampled_from([None, None, 0, 1, 3]))
    document = draw(documents(width))
    note("\n".join(document.lines))
    return width, slack, document


# ---------------------------------------------------------------------------
# Properties


@unittest.skipUnless(markdown_reflow.nvim_binary(), "nvim is not installed")
class TestMarkdownReflow(unittest.TestCase):

    @given(cases())
    def test_whole_buffer_reflow(self, case):
        width, slack, document = case
        effective_slack = DEFAULT_SLACK if slack is None else slack
        once, twice = reflow(document.lines, [[BUFFER], [BUFFER, BUFFER]], textwidth=width, slack=slack)
        expected = document.expected(lambda block: whole_buffer_wrap(block, width, effective_slack))
        self.assertEqual(expected, once)
        self.assertEqual(once, twice, "reflow is idempotent")
        self.assertEqual(render(document.lines), render(once), "rendered HTML is unchanged")

    @given(cases(), st.data())
    def test_targeted_reflow(self, case, data):
        width, slack, document = case
        first_line, target = data.draw(st.sampled_from(document.prose_spans()))
        line = first_line + data.draw(st.integers(0, len(target.lines) - 1))
        [result] = reflow(document.lines, [[line]], textwidth=width, slack=slack)
        expected = document.expected(
            lambda block: greedy_wrap(block.units, block.first_prefix, block.next_prefix, width)
            if block is target else block.lines)
        self.assertEqual(expected, result)
        self.assertEqual(render(document.lines), render(result), "rendered HTML is unchanged")

    @given(
        st.lists(plain_words, min_size=12, max_size=40),
        st.integers(20, 100),
        st.sampled_from([None, 0, 1, 3]),
        st.integers(-3, 6),
        st.sampled_from(CONTAINERS),
    )
    def test_keep_window(self, units, width, slack, offset, container):
        """A whole-buffer reflow keeps exactly the wraps inside the slack window."""
        effective_slack = DEFAULT_SLACK if slack is None else slack
        first_prefix, next_prefix = container
        lines = greedy_wrap(units, first_prefix, next_prefix, width + offset)
        window = [greedy_wrap(units, first_prefix, next_prefix, candidate)
                  for candidate in range(width, width + effective_slack + 1)]
        [result] = reflow(lines, [[BUFFER]], textwidth=width, slack=slack)
        self.assertEqual(lines if lines in window else window[0], result)

    @given(
        st.lists(plain_words, min_size=1, max_size=6),
        st.sampled_from(HAZARDS),
        st.lists(plain_words, max_size=4),
        st.integers(0, 4),
        st.sampled_from(CONTAINERS),
    )
    def test_hazard_at_the_margin(self, before, hazard, after, overflow, container):
        """A hazard that overflows never starts a line, and the HTML is unchanged."""
        first_prefix, next_prefix = container
        units = before + [hazard] + after
        width = len(first_prefix + " ".join(before)) + overflow
        lines = [first_prefix + " ".join(units)]
        [result] = reflow(lines, [[1]], textwidth=width)
        self.assertEqual(greedy_wrap(units, first_prefix, next_prefix, width), result)
        for line in result[1:]:
            self.assertFalse(is_hazard(line[len(next_prefix):].split(" ")[0]), result)
        self.assertEqual(render(lines), render(result), "rendered HTML is unchanged")


if __name__ == "__main__":
    unittest.main()
