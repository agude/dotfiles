"""Run the Vim Markdown formatter in an isolated headless Neovim.

Shared by tests/test_markdown_reflow_properties.py and
tests/check_markdown_corpus.py. Each call starts one Neovim process with only
this repository's vim/ directory on the runtime path, so the user's own
configuration and plugins cannot affect the result.
"""

from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

REPO = Path(__file__).resolve().parents[1]
VIM_DIR = REPO / "vim"
DRIVER = REPO / "tests" / "markdown_reflow_driver.vim"

BUFFER = "buffer"


def nvim_binary() -> str | None:
    return shutil.which("nvim")


def reflow(
    lines: list[str],
    ops: list[list[str | int]],
    *,
    textwidth: int = 78,
    slack: int | None = None,
    filetype: str = "liquid.markdown",
) -> list[list[str]]:
    """Return the buffer after each op; every op starts from `lines`.

    A step is BUFFER for :MarkdownReflow or a 1-based line number for gqq.
    """
    binary = nvim_binary()
    if binary is None:
        raise RuntimeError("nvim is not installed")
    job = {
        "lines": lines,
        "filetype": filetype,
        "textwidth": textwidth,
        "slack": slack,
        "ops": ops,
    }
    with tempfile.TemporaryDirectory() as scratch:
        scratch_path = Path(scratch)
        job_path = scratch_path / "in.json"
        out_path = scratch_path / "out.json"
        job_path.write_text(json.dumps(job), encoding="utf-8")
        env = {
            **os.environ,
            "REFLOW_IN": str(job_path),
            "REFLOW_OUT": str(out_path),
            "REFLOW_VIM": str(VIM_DIR),
            # Keep site directories and state out of the user's home.
            "XDG_CONFIG_HOME": str(scratch_path / "config"),
            "XDG_DATA_HOME": str(scratch_path / "data"),
            "XDG_STATE_HOME": str(scratch_path / "state"),
            "XDG_CACHE_HOME": str(scratch_path / "cache"),
        }
        subprocess.run(
            [
                binary, "--headless", "-u", "NONE", "-i", "NONE", "-n",
                "--cmd", "let &rtp = $REFLOW_VIM . ',' . &rtp . ',' . $REFLOW_VIM . '/after'",
                "--cmd", "filetype plugin on",
                "-S", str(DRIVER),
            ],
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            timeout=30,
            check=True,
        )
        output = json.loads(out_path.read_text(encoding="utf-8"))
    if "error" in output:
        raise RuntimeError(output["error"])
    return output["results"]
