#!/usr/bin/env python3
"""Make.py --bazel adapter for a bounded GitHub-hosted Mac job."""
import os
from pathlib import Path
import signal
import subprocess
import sys
import time


def run_build(command, timeout):
    """Return True only for Bazel's INTERRUPTED exit after our deadline."""
    if timeout <= 0:
        raise SystemExit("Setup exhausted the build budget")
    with subprocess.Popen(command) as client:
        try:
            status = client.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            print("::notice::Stopping Bazel to save completed actions for the next Mac", flush=True)
            client.send_signal(signal.SIGINT)
            status = client.wait(timeout=180)
            if status == 8:  # Bazel ExitCode.INTERRUPTED
                return True
    if status != 0:
        raise SystemExit(status)
    return False


def main():
    sys.path.insert(0, str(Path.cwd() / "build-system/Make"))
    from BazelLocation import locate_bazel

    bazel = locate_bazel(os.getcwd(), None, None)
    args = sys.argv[1:]
    if not args or args[0] != "build":
        # Make.py checks the pinned Bazel version before configuring the app.
        os.execv(bazel, [bazel, *args])

    # Override Make.py's async uploads so completed results reach disk before SIGINT.
    deadline = int(os.environ["YUGRAM_DEADLINE"])
    # Leave capacity for the runner and Xcode on a shared hosted Mac.
    jobs = min(3, max(1, (os.cpu_count() or 2) - 1))
    command = [bazel, *args, "--noremote_cache_async", f"--jobs={jobs}"]
    if run_build(command, deadline - time.time()):
        cache = Path(os.environ["RUNNER_TEMP"]) / "yugram-bazel"
        entries = sum(1 for p in (cache / "ac").rglob("*") if p.is_file())
        if not entries:
            raise SystemExit("Bazel did not cache any finished actions")
        print(f"Saving {entries} cached actions")
        with open(os.environ["GITHUB_OUTPUT"], "a") as output:
            print("paused=true", file=output)


if __name__ == "__main__":
    main()
