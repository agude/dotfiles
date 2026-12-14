# /// script
# requires-python = ">=3.12"
# dependencies = []
# ///
"""Exercise the mutation runner's memory cap against real processes."""

from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent / 'mutation'))
sys.dont_write_bytecode = True

import runner  # noqa: E402

MEMORY_MB = 256
LEAK = """{python} -c '
blocks = []
while True:
    blocks.append(bytearray(1 << 20))
'"""


def wait_for_zombie(pid):
    """Wait for a child to exit without reaping it; macOS lacks os.waitid."""
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        state = subprocess.run(['ps', '-o', 'stat=', '-p', str(pid)],
                               capture_output=True, text=True, check=False).stdout
        if state.startswith('Z'):
            return
        time.sleep(0.05)
    raise AssertionError(f'process {pid} did not become a zombie')


class MemoryCapTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)

    def run_command(self, command):
        return runner.run_tests(
            self.root, {'test': command, 'memory_mb': MEMORY_MB}, timeout=30)

    def test_unbounded_allocation_is_a_kill(self):
        outcome, _, _ = self.run_command(LEAK)
        self.assertEqual(outcome, 'killed')

    @unittest.skipUnless(sys.platform == 'darwin', 'only macOS samples memory')
    def test_exit_between_sample_and_kill_does_not_abort_the_run(self):
        def exceed_limit_after_exit(pgid):
            wait_for_zombie(pgid)
            return (MEMORY_MB + 1) * 1024

        with patch.object(runner, 'group_rss_kib', exceed_limit_after_exit):
            outcome, _, _ = self.run_command('sleep 0.5')
        self.assertEqual(outcome, 'killed')


if __name__ == '__main__':
    unittest.main()
