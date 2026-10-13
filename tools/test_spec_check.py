"""TC-SYS-009: the report never turns missing or partial evidence into PASS."""
import copy
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from tools import spec_check


def case(cid, layer="UNIT", classification="REQUIREMENT"):
    return {"id": cid, "layer": layer, "classification": classification, "platform": "BOTH"}


EV = {
    "runner": {"swift": True, "swift_scenarios": True, "kotlin": True, "python": True},
    "swift_scenarios": {"S1": True, "S2": False, "D1": True},
    "kotlin_scenarios": {"S1": True, "S2": True, "D1": True},
    "swift": {"Suite": True},
    "kotlin": {},
    "python": {},
    "android": {"someTest": True},
    "replay_match": True,
}


class DecideTest(unittest.TestCase):
    def test_no_evidence_is_not_run(self):
        self.assertEqual(spec_check.decide(case("TC-X-1"), [], EV)[0], "NOT_RUN")

    def test_both_platforms_must_pass(self):
        scenarios = [{"id": "S2", "cases": ["TC-X-2"], "platform": "IOS"}]
        status, actual, _ = spec_check.decide(case("TC-X-2"), scenarios, EV)
        self.assertEqual(status, "FAIL")
        self.assertEqual(actual["failed"], ["scenario S2 (Swift)"])

    def test_unit_pass(self):
        scenarios = [{"id": "S1", "cases": ["TC-X-3"], "platform": "IOS"}]
        self.assertEqual(spec_check.decide(case("TC-X-3"), scenarios, EV)[0], "PASS")

    def test_missing_runner_result_is_not_run(self):
        scenarios = [{"id": "S9", "cases": ["TC-X-4"], "platform": "IOS"}]
        self.assertEqual(spec_check.decide(case("TC-X-4"), scenarios, EV)[0], "NOT_RUN")

    def test_integration_with_domain_replay_stays_not_run(self):
        scenarios = [{"id": "D1", "cases": ["TC-X-5"], "platform": "IOS", "domainOnly": True}]
        status, actual, partial = spec_check.decide(case("TC-X-5", layer="INTEGRATION"), scenarios, EV)
        self.assertEqual(status, "NOT_RUN")
        self.assertIsNone(actual)
        self.assertEqual(partial[0]["kind"], "DOMAIN_REPLAY")

    def test_failed_runner_cannot_supply_pass(self):
        ev = copy.deepcopy(EV)
        ev["runner"]["kotlin"] = False
        scenarios = [{"id": "S1", "cases": ["TC-X-3"], "platform": "IOS"}]
        self.assertEqual(spec_check.decide(case("TC-X-3"), scenarios, ev)[0], "NOT_RUN")

    def test_known_failure_is_not_hidden_by_missing_evidence(self):
        ev = copy.deepcopy(EV)
        ev["kotlin_scenarios"] = {}
        scenarios = [{"id": "S2", "cases": ["TC-X-2"], "platform": "IOS"}]
        self.assertEqual(spec_check.decide(case("TC-X-2"), scenarios, ev)[0], "FAIL")

    def test_failed_component_runner_cannot_supply_pass(self):
        ev = copy.deepcopy(EV)
        ev["runner"]["swift"] = False
        self.assertIsNone(spec_check.lookup(ev, "swift", "Suite"))

    def test_device_case_stays_not_run(self):
        self.assertEqual(spec_check.decide(case("TC-X-6", layer="DEVICE"), [], EV)[0], "NOT_RUN")


class EvidenceTest(unittest.TestCase):
    def test_skipped_junit_test_is_not_pass(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / "result.xml"
            file.write_text('<testsuite><testcase classname="C" name="skip"><skipped/></testcase>'
                            '<testcase classname="C" name="ok"/></testsuite>')
            results = spec_check.junit_results(str(file))
        self.assertIsNone(results["skip"])
        self.assertIsNone(results["C"])
        self.assertTrue(results["ok"])

    def test_duplicate_junit_result_cannot_hide_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / "result.xml"
            file.write_text('<testsuite><testcase classname="C" name="same"><failure/></testcase>'
                            '<testcase classname="C" name="same"/></testsuite>')
            results = spec_check.junit_results(str(file))
        self.assertFalse(results["same"])
        self.assertFalse(results["C.same"])
        self.assertFalse(results["C"])

    def test_failed_build_does_not_reuse_old_files_or_crash(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(spec_check, "ROOT", directory):
            stale = Path(directory) / "android/core/build/replay/scenarios.txt"
            stale.parent.mkdir(parents=True)
            stale.write_text("SCENARIO old PASS\n")
            junit = Path(directory) / "android/core/build/test-results/test/old.xml"
            junit.parent.mkdir(parents=True)
            junit.write_text('<testsuite><testcase classname="C" name="old"/></testsuite>')
            failed = subprocess.CompletedProcess([], 1, stdout="CROSS_PLATFORM_REPLAY MATCH", stderr="failed")
            with patch.object(spec_check, "swift_results", return_value=(False, {}, "")), \
                    patch.object(spec_check, "run", return_value=failed):
                evidence = spec_check.collect_evidence()
            self.assertFalse(stale.exists())
            self.assertFalse(junit.exists())
        self.assertEqual(evidence["kotlin_scenarios"], {})
        self.assertEqual(evidence["kotlin"], {})
        self.assertFalse(evidence["replay_match"])
        self.assertFalse(evidence["python"]["spec_check_tests"])

    def test_device_results_include_explicit_bundles_by_mtime(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(spec_check, "ROOT", directory):
            old = Path(directory) / "ios/App/build-device/Logs/Test/Z-old.xcresult"
            new = Path(directory) / "reports/device-2026-10-11/A-new.xcresult"
            for file, timestamp in [(old, 100), (new, 200)]:
                file.mkdir(parents=True)
                os.utime(file, (timestamp, timestamp))
            data = {"testNodes": [{"nodeType": "Test Case", "name": "passed()", "result": "Passed"},
                                  {"nodeType": "Test Case", "name": "skipped()", "result": "Skipped"}],
                    "devices": [{"modelName": "iPhone", "osVersion": "27", "osBuildNumber": "test"}]}
            result = subprocess.CompletedProcess([], 0, stdout=json.dumps(data), stderr="")
            with patch.object(spec_check, "run", return_value=result) as run:
                runs = spec_check.device_runs()
            self.assertEqual(run.call_args.args[0][-1], str(new))
            self.assertEqual(runs[0]["tests"], [("passed", True), ("skipped", None)])
            self.assertEqual(runs[0]["source"], "reports/device-2026-10-11/A-new.xcresult")

    def test_missing_executable_becomes_failed_runner(self):
        with patch.object(spec_check.subprocess, "run", side_effect=FileNotFoundError("missing")):
            self.assertNotEqual(spec_check.run(["missing"]).returncode, 0)


class SummaryTest(unittest.TestCase):
    def test_exit_success_requires_all_current_unit_evidence(self):
        ev = copy.deepcopy(EV)
        ev["python"]["spec_check_tests"] = True
        cases = [dict(case("A"), executionStatus="PASS"),
                 dict(case("B", layer="DEVICE"), executionStatus="NOT_RUN")]
        self.assertTrue(spec_check.verification_passed(cases, ev, []))
        self.assertFalse(spec_check.verification_passed(cases, ev, ["structure error"]))
        self.assertFalse(spec_check.verification_passed([], ev, []))
        for status in ("NOT_RUN", "FAIL"):
            cases[0]["executionStatus"] = status
            self.assertFalse(spec_check.verification_passed(cases, ev, []))
        cases[0]["executionStatus"] = "PASS"
        ev["python"]["spec_check_tests"] = False
        self.assertFalse(spec_check.verification_passed(cases, ev, []))
        ev["python"]["spec_check_tests"] = True
        ev["runner"] = {}
        self.assertFalse(spec_check.verification_passed(cases, ev, []))

    def test_known_limitations_never_count_as_pass(self):
        cases = [dict(case("A"), executionStatus="PASS"),
                 dict(case("B", classification="KNOWN_LIMITATION"), executionStatus="PASS"),
                 dict(case("C", layer="DEVICE"), executionStatus="NOT_RUN")]
        s = spec_check.summarize(cases)
        self.assertEqual(s["requirementPass"], 1)
        self.assertEqual(s["requirementCases"], 2)
        self.assertEqual(s["knownLimitationCountedAsPass"], 0)
        self.assertEqual(s["byLayer"]["DEVICE"], {"NOT_RUN": 1})

    def test_markdown_parser_reads_case_metadata(self):
        md = "\n#### TC-A-001 · 제목\n\n`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **NOT_RUN**  \n" \
             "요구사항: FR-01, FR-02  \n예상 상태: `IDLE`\n"
        parsed = spec_check.parse_markdown_cases(md)
        self.assertEqual(parsed["TC-A-001"]["requirements"], ["FR-01", "FR-02"])
        self.assertEqual(parsed["TC-A-001"]["expected"], "IDLE")
        with self.assertRaisesRegex(ValueError, "duplicate markdown"):
            spec_check.parse_markdown_cases(md + md)


if __name__ == "__main__":
    unittest.main()
