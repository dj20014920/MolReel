import json
import pathlib
import plistlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from generate_target_shortcuts import ROOT, build


def intents(workflow, suffix):
    return [a["WFWorkflowActionParameters"] for a in workflow["WFWorkflowActions"]
            if a["WFWorkflowActionIdentifier"].endswith("." + suffix)]


def token_source(params):
    return params["token"]["Value"]["attachmentsByRange"]["{0, 1}"]["OutputUUID"]


class CompleteAutomationTests(unittest.TestCase):
    def setUp(self):
        seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
        self.apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
        self.workflows = build(seed, self.apps)

    def test_every_catalog_app_has_all_three_bound_automations(self):
        self.assertEqual(len(self.workflows), len(self.apps) * 3)
        for app in self.apps:
            for event in ("Entry", "Exit", "Notification"):
                workflow = self.workflows[f"Target-{app['bundleId']}-{event}"]
                trigger = workflow["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]
                binding = trigger.get("WFSelectedApps", trigger.get("SelectedApps"))
                self.assertEqual(binding["BundleIdentifier"], app["bundleId"])
                self.assertNotIn("TeamIdentifier", binding)

    def test_no_shared_helper_shortcut_remains(self):
        self.assertNotIn("MolReel", self.workflows)
        for name, workflow in self.workflows.items():
            self.assertEqual([a for a in workflow["WFWorkflowActions"]
                              if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.runworkflow"], [], name)

    def test_conditionals_are_well_nested(self):
        for name, workflow in self.workflows.items():
            stack = []
            for index, entry in enumerate(workflow["WFWorkflowActions"]):
                if entry["WFWorkflowActionIdentifier"] != "is.workflow.actions.conditional":
                    continue
                params = entry["WFWorkflowActionParameters"]
                mode = params["WFControlFlowMode"]
                group = params["GroupingIdentifier"]
                if mode == 0:
                    stack.append(group)
                else:
                    self.assertTrue(stack and stack[-1] == group, (name, index, mode))
                    if mode == 2:
                        stack.pop()
            self.assertEqual(stack, [], name)

    def test_every_attachment_points_to_an_earlier_action(self):
        for name, workflow in self.workflows.items():
            seen = set()

            def walk(value):
                if isinstance(value, dict):
                    if value.get("Type") == "ActionOutput":
                        self.assertIn(value.get("OutputUUID"), seen, (name, value.get("OutputName")))
                    for child in value.values():
                        walk(child)
                elif isinstance(value, list):
                    for child in value:
                        walk(child)

            for entry in workflow["WFWorkflowActions"]:
                params = entry["WFWorkflowActionParameters"]
                walk(params)
                if "UUID" in params:
                    seen.add(params["UUID"])

    def test_allowed_guards_close_after_acknowledge(self):
        for name, workflow in self.workflows.items():
            stack = []
            for entry in workflow["WFWorkflowActions"]:
                params = entry["WFWorkflowActionParameters"]
                if entry["WFWorkflowActionIdentifier"] != "is.workflow.actions.conditional":
                    if entry["WFWorkflowActionIdentifier"].endswith(".AcknowledgeOperationIntent"):
                        for frame in stack:
                            frame["acked"] = True
                    continue
                mode = params["WFControlFlowMode"]
                if mode == 0 and params.get("WFCondition") == 3:
                    stack.append({"group": params["GroupingIdentifier"], "acked": False})
                elif mode == 2:
                    for index in range(len(stack) - 1, -1, -1):
                        if stack[index]["group"] == params["GroupingIdentifier"]:
                            self.assertTrue(stack[index]["acked"], (name, "allowed guard closed before acknowledgement"))
                            del stack[index:]
                            break
            self.assertEqual(stack, [], name)

    def test_every_inline_ack_receives_its_validation_result(self):
        for name, workflow in self.workflows.items():
            validates = intents(workflow, "ValidateOperationIntent")
            acks = intents(workflow, "AcknowledgeOperationIntent")
            expected = 4 if name.endswith("-Notification") else 2
            self.assertEqual(len(validates), expected, name)
            self.assertEqual(len(acks), expected, name)
            for ack, validate in zip(acks, validates):
                self.assertEqual(ack["validatedBrightness"]["Value"]["OutputUUID"], validate["UUID"], name)

    def test_inline_writes_start_from_the_begin_token_and_restore_from_end(self):
        for name, workflow in self.workflows.items():
            begin_id = intents(workflow, "HandleConfiguredAppIntent")[0]["UUID"]
            validates = intents(workflow, "ValidateOperationIntent")
            acks = intents(workflow, "AcknowledgeOperationIntent")
            self.assertEqual(token_source(validates[0]), begin_id, name)
            self.assertEqual(token_source(acks[0]), begin_id, name)
            if name.endswith("-Notification"):
                end_id = intents(workflow, "EndNotificationWindowIntent")[0]["UUID"]
                self.assertEqual(token_source(validates[2]), end_id, name)
                self.assertEqual(token_source(acks[2]), end_id, name)

    def test_notification_wait_and_end_keep_the_original_window_token(self):
        for name, workflow in self.workflows.items():
            if not name.endswith("-Notification"):
                continue
            begin_id = intents(workflow, "HandleConfiguredAppIntent")[0]["UUID"]
            for kind in ("WaitForNotificationWindowIntent", "EndNotificationWindowIntent"):
                self.assertEqual(token_source(intents(workflow, kind)[0]), begin_id, name)

    def test_target_completion_receives_the_begin_token(self):
        for name, workflow in self.workflows.items():
            begin_id = intents(workflow, "HandleConfiguredAppIntent")[0]["UUID"]
            complete = intents(workflow, "CompleteAutomationConnectionIntent")[0]
            self.assertEqual(token_source(complete), begin_id, name)


if __name__ == "__main__":
    unittest.main()
