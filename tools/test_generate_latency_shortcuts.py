import json
import plistlib
import unittest

from generate_shortcuts import ROOT
from generate_latency_shortcuts import build_variants


class LatencyFixturesTests(unittest.TestCase):
    def setUp(self):
        seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
        apps = [app for app in json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
                if app["bundleId"] in ("com.burbn.instagram", "com.atebits.Tweetie2")]
        self.variants = build_variants(seed, apps)

    def test_fast_removes_only_the_preflight_and_its_guard(self):
        baseline = self.variants["Latency-Baseline"]["WFWorkflowActions"]
        fast = self.variants["Latency-Fast"]["WFWorkflowActions"]
        kinds = lambda nodes: [node["WFWorkflowActionIdentifier"] for node in nodes]
        self.assertEqual(kinds(baseline[2:-1]), kinds(fast))
        self.assertEqual(kinds(fast)[0], "is.workflow.actions.getdevicedetails")
        self.assertEqual(sum(kind.endswith("BeginBrightnessIntent") for kind in kinds(fast)), 1)
        self.assertEqual(sum(kind.endswith("SettleBrightnessIntent") for kind in kinds(fast)), 2)
        begin = next(node["WFWorkflowActionParameters"] for node in fast
                     if node["WFWorkflowActionIdentifier"].endswith("BeginBrightnessIntent"))
        self.assertEqual(begin["appId"], "*")
        self.assertIn("triggerApp", begin)
        self.assertIn("notificationDate", begin)

    def test_native_never_dims_or_uses_an_app_intent(self):
        nodes = self.variants["Latency-Native"]["WFWorkflowActions"]
        self.assertEqual([node["WFWorkflowActionIdentifier"] for node in nodes],
                         ["is.workflow.actions.getdevicedetails", "is.workflow.actions.setbrightness"])
        self.assertEqual(nodes[1]["WFWorkflowActionParameters"]["WFBrightness"]["Value"]["OutputUUID"],
                         nodes[0]["WFWorkflowActionParameters"]["UUID"])

    def test_fixtures_have_unique_triggers_and_valid_output_references(self):
        triggers = []
        for name, workflow in self.variants.items():
            triggers.append(workflow["WFWorkflowTriggers"][0]["WFTriggerUUID"])
            self.assertEqual(workflow["WFWorkflowName"], name)
            seen = set()
            stack = []

            def walk(value):
                if isinstance(value, dict):
                    if value.get("Type") == "ActionOutput":
                        self.assertIn(value["OutputUUID"], seen)
                    for child in value.values():
                        walk(child)
                elif isinstance(value, list):
                    for child in value:
                        walk(child)

            for node in workflow["WFWorkflowActions"]:
                params = node["WFWorkflowActionParameters"]
                walk(params)
                if "UUID" in params:
                    seen.add(params["UUID"])
                if node["WFWorkflowActionIdentifier"] == "is.workflow.actions.conditional":
                    if params["WFControlFlowMode"] == 0:
                        stack.append(params["GroupingIdentifier"])
                    else:
                        self.assertEqual(stack.pop(), params["GroupingIdentifier"])
            self.assertFalse(stack)
        self.assertEqual(len(set(triggers)), 4)


if __name__ == "__main__":
    unittest.main()
