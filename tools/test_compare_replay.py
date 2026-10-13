"""TC-SYS-010: equality is insufficient without complete, passing replay evidence."""
import subprocess
import unittest
from unittest.mock import patch

from tools import compare_replay


class ReplayTest(unittest.TestCase):
    def test_complete_scenarios_pass(self):
        text = "SCENARIO S1 PASS 0123456789abcdef\nTOTAL 1 FAILED 0\n"
        self.assertTrue(compare_replay.validate_output("scenarios", text, ["S1"]))
        self.assertFalse(compare_replay.validate_output("scenarios", text, ["S1", "S2"]))

    def test_empty_failed_truncated_and_duplicate_scenarios_fail(self):
        for text in ("", "TOTAL 0 FAILED 0", "SCENARIO S1 PASS 0123456789abcdef",
                     "SCENARIO S1 FAIL 0123456789abcdef\nTOTAL 1 FAILED 1",
                     "SCENARIO S1 PASS 0123456789abcdef\nTOTAL 2 FAILED 0",
                     "SCENARIO S1 PASS 0123456789abcdef\n" * 2 + "TOTAL 2 FAILED 0"):
            with self.subTest(text=text):
                self.assertFalse(compare_replay.validate_output("scenarios", text))

    def test_fuzz_requires_every_seed_and_zero_violations(self):
        text = "\n".join(f"SEED {seed} 0123456789abcdef 50" for seed in range(1, 10001))
        text += "\nTRANSITION IDLE>ARMED 1\nFUZZ histories=10000 reducerSteps=500000 violations=0 digest=0123456789abcdef"
        self.assertTrue(compare_replay.validate_output("fuzz", text))
        for bad in (text.replace("violations=0", "violations=1"),
                    text.replace("reducerSteps=500000", "reducerSteps=499999"),
                    text.replace("SEED 2 ", "SEED 1 "),
                    text.split("\n", 1)[1], ""):
            self.assertFalse(compare_replay.validate_output("fuzz", bad))

    def test_swift_failure_is_not_ignored(self):
        with patch.object(compare_replay.subprocess, "run", side_effect=subprocess.CalledProcessError(1, "swift")) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                compare_replay.swift("scenarios", "unused")
            self.assertTrue(run.call_args.kwargs["check"])


if __name__ == "__main__":
    unittest.main()
