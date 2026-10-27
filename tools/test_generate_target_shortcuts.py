import json
import pathlib
import plistlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from generate_target_shortcuts import ROOT, build


class CompleteAutomationTests(unittest.TestCase):
    def setUp(self):
        seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
        self.apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
        self.workflows = build(seed, self.apps)

    def test_every_catalog_app_has_all_three_bound_automations(self):
        self.assertEqual(len(self.workflows), 1 + len(self.apps) * 3)
        for app in self.apps:
            for event in ("Entry", "Exit", "Notification"):
                workflow = self.workflows[f"Target-{app['bundleId']}-{event}"]
                trigger = workflow["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]
                binding = trigger.get("WFSelectedApps", trigger.get("SelectedApps"))
                self.assertEqual(binding["BundleIdentifier"], app["bundleId"])
                self.assertNotIn("TeamIdentifier", binding)

    def test_empty_event_tokens_cannot_invoke_the_connection_setup_branch(self):
        for name, workflow in self.workflows.items():
            if name == "MolReel":
                continue
            guards = []
            for action in workflow["WFWorkflowActions"]:
                params = action["WFWorkflowActionParameters"]
                if action["WFWorkflowActionIdentifier"] == "is.workflow.actions.conditional":
                    if params["WFControlFlowMode"] == 0:
                        guards.append(params)
                    elif params["WFControlFlowMode"] == 2:
                        guards.pop()
                if action["WFWorkflowActionIdentifier"] == "is.workflow.actions.runworkflow":
                    self.assertTrue(guards, name)
                    self.assertEqual(guards[-1]["WFCondition"], 100, name)
                    self.assertEqual(guards[-1]["WFInput"]["Variable"], params["WFInput"], name)
            self.assertFalse(guards, name)

    def test_notification_wait_and_end_keep_the_original_window_token(self):
        for name, workflow in self.workflows.items():
            if not name.endswith("-Notification"):
                continue
            intents = {a["WFWorkflowActionIdentifier"].split(".")[-1]: a["WFWorkflowActionParameters"]
                       for a in workflow["WFWorkflowActions"] if a["WFWorkflowActionIdentifier"].startswith("app.")}
            begin_id = intents["HandleConfiguredAppIntent"]["UUID"]
            for kind in ("WaitForNotificationWindowIntent", "EndNotificationWindowIntent"):
                variable = intents[kind]["token"]["Value"]["attachmentsByRange"]["{0, 1}"]
                self.assertEqual(variable["OutputUUID"], begin_id, name)

    def test_common_ack_receives_the_actual_validation_result(self):
        actions = self.workflows["MolReel"]["WFWorkflowActions"]
        validate = next(a["WFWorkflowActionParameters"] for a in actions if a["WFWorkflowActionIdentifier"].endswith(".ValidateOperationIntent"))
        ack = next(a["WFWorkflowActionParameters"] for a in actions if a["WFWorkflowActionIdentifier"].endswith(".AcknowledgeOperationIntent"))
        self.assertEqual(ack["validatedBrightness"]["Value"]["OutputUUID"], validate["UUID"])


if __name__ == "__main__":
    unittest.main()
