import os
import signal
import subprocess
import sys
import time
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "mediaremote-adapter/mediaremote-adapter.pl"
FRAMEWORK = REPO / "mediaremote-adapter/MediaRemoteAdapter.framework"
STREAM = ["/usr/bin/perl", str(SCRIPT), str(FRAMEWORK), "stream", "--micros"]
LIFELINE = "--end-with-stdin"
SETTLE = 1
LIMIT = 3
CLOSING_DELAYS = [milliseconds / 1000 for milliseconds in range(31)] * 6
AT_ONCE = 8

MIDDLE = """
import subprocess, sys
helper = subprocess.Popen(sys.argv[1:], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)
print(helper.pid, flush=True)
sys.stdin.readline()
helper.stdin.close()
helper.wait()
"""


def processes():
    listing = subprocess.run(["/bin/ps", "-Ao", "pid=,ppid=,stat="], capture_output=True, text=True, check=True)
    rows = (line.split() for line in listing.stdout.splitlines())
    return {int(pid): (int(parent), state) for pid, parent, state in rows}


def with_children(pid):
    running = processes()
    found = [pid]
    for current in found:
        found += [child for child, (parent, _) in running.items() if parent == current]
    return found


def alive(pids):
    running = processes()
    return [pid for pid in pids if pid in running and not running[pid][1].startswith("Z")]


def left_after_limit(pids):
    deadline = time.monotonic() + LIMIT
    while alive(pids) and time.monotonic() < deadline:
        time.sleep(0.05)
    return alive(pids)


def group_is_empty(group):
    try:
        os.killpg(group, 0)
    except (ProcessLookupError, PermissionError):
        return True
    return False


def ends_after(delay):
    helper = subprocess.Popen(
        [*STREAM, LIFELINE], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, start_new_session=True
    )
    time.sleep(delay)
    helper.stdin.close()
    deadline = time.monotonic() + LIMIT
    while time.monotonic() < deadline:
        if helper.poll() is not None and group_is_empty(helper.pid):
            return True
        time.sleep(0.02)
    if not group_is_empty(helper.pid):
        os.killpg(helper.pid, signal.SIGKILL)
    helper.wait()
    return False


@unittest.skipUnless(sys.platform == "darwin", "the adapter runs on macOS only")
@unittest.skipUnless(FRAMEWORK.exists(), f"{FRAMEWORK} is missing")
class LifetimeTests(unittest.TestCase):
    def start(self, *options):
        middle = subprocess.Popen(
            [sys.executable, "-c", MIDDLE, *STREAM, *options],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            text=True,
        )
        started = []
        self.addCleanup(self.stop, middle, started)
        started.append(int(middle.stdout.readline()))
        time.sleep(SETTLE)
        started[:] = with_children(started[0])
        self.assertEqual(alive(started), started, "the helper ended before the test began")
        return middle, started

    def stop(self, middle, started):
        for pid in alive(started):
            os.kill(pid, signal.SIGKILL)
        middle.kill()
        middle.wait()
        middle.stdin.close()
        middle.stdout.close()

    def test_ends_when_the_pipe_closes(self):
        middle, started = self.start(LIFELINE)
        middle.stdin.write("\n")
        middle.stdin.flush()
        self.assertEqual(left_after_limit(started), [])

    def test_ends_when_the_app_is_killed(self):
        middle, started = self.start(LIFELINE)
        middle.kill()
        self.assertEqual(left_after_limit(started), [])

    def test_leaves_no_watcher_when_the_helper_is_killed(self):
        _, started = self.start(LIFELINE)
        self.assertEqual(len(started), 2)
        os.kill(started[0], signal.SIGKILL)
        self.assertEqual(left_after_limit(started), [])

    def test_ends_when_the_pipe_closes_during_the_start(self):
        with ThreadPoolExecutor(AT_ONCE) as pool:
            left = [delay for delay, ended in zip(CLOSING_DELAYS, pool.map(ends_after, CLOSING_DELAYS)) if not ended]
        self.assertEqual(left, [])

    def test_ignores_standard_input_unless_asked(self):
        helper = subprocess.Popen(STREAM, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
        self.addCleanup(helper.wait)
        self.addCleanup(helper.kill)
        time.sleep(SETTLE)
        self.assertIsNone(helper.poll())
        self.assertEqual(with_children(helper.pid), [helper.pid])


if __name__ == "__main__":
    unittest.main()
