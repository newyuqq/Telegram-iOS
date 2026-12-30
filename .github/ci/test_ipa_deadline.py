"""Exercise the actual child process and SIGINT handling without building the app."""
from pathlib import Path
import runpy
import sys
import unittest

run_build = runpy.run_path(str(Path(__file__).with_name("ipa-bazel.py")))["run_build"]


class BuildDeadlineTests(unittest.TestCase):
    def test_finished(self):
        self.assertFalse(run_build(["/usr/bin/true"], 5))

    def test_failure_and_external_interrupt_propagate(self):
        for code in (1, 8):
            with self.assertRaises(SystemExit) as error:
                run_build([sys.executable, "-c", f"raise SystemExit({code})"], 5)
            self.assertEqual(error.exception.code, code)

    def test_planned_interrupt(self):
        child = """import signal, sys, time
signal.signal(signal.SIGINT, lambda *_: sys.exit(8))
time.sleep(30)
"""
        self.assertTrue(run_build([sys.executable, "-c", child], 2))

    def test_setup_over_budget(self):
        with self.assertRaises(SystemExit):
            run_build(["/usr/bin/true"], 0)


if __name__ == "__main__":
    unittest.main()
