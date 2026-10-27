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
        validates = [a["WFWorkflowActionParameters"] for a in actions
                     if a["WFWorkflowActionIdentifier"].endswith(".ValidateOperationIntent")]
        acks = [a["WFWorkflowActionParameters"] for a in actions
                if a["WFWorkflowActionIdentifier"].endswith(".AcknowledgeOperationIntent")]
        verified = [ack for ack in acks if "validatedBrightness" in ack]
        self.assertEqual(len(validates), 2)
        self.assertEqual(len(verified), 2)
        for ack, validate in zip(verified, validates):
            self.assertEqual(ack["validatedBrightness"]["Value"]["OutputUUID"], validate["UUID"],
                             ack["UUID"])

    def test_common_setup_records_connection_without_running_itself(self):
        actions = self.workflows["MolReel"]["WFWorkflowActions"]
        self.assertEqual([a for a in actions if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.runworkflow"], [])
        prepare = next(a["WFWorkflowActionParameters"] for a in actions
                       if a["WFWorkflowActionIdentifier"].endswith(".PrepareAutomationConnectionIntent"))
        setup_ack = next(a["WFWorkflowActionParameters"] for a in actions
                         if a["WFWorkflowActionIdentifier"].endswith(".AcknowledgeOperationIntent")
                         and "validatedBrightness" not in a["WFWorkflowActionParameters"])
        token = setup_ack["token"]["Value"]["attachmentsByRange"]["{0, 1}"]
        self.assertEqual(token["OutputUUID"], prepare["UUID"])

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

    def test_common_allowed_guard_closes_after_acknowledge(self):
        actions = self.workflows["MolReel"]["WFWorkflowActions"]
        stack = []
        for entry in actions:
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
                        self.assertTrue(stack[index]["acked"], "allowed guard closed before acknowledgement")
                        del stack[index:]
                        break
        self.assertEqual(stack, [])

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

            for index, entry in enumerate(workflow["WFWorkflowActions"]):
                params = entry["WFWorkflowActionParameters"]
                walk(params)
                if "UUID" in params:
                    seen.add(params["UUID"])

    def test_target_completion_receives_the_begin_token(self):
        for name, workflow in self.workflows.items():
            if name == "MolReel":
                continue
            intents = {a["WFWorkflowActionIdentifier"].split(".")[-1]: a["WFWorkflowActionParameters"]
                       for a in workflow["WFWorkflowActions"] if a["WFWorkflowActionIdentifier"].startswith("app.")}
            complete = intents["CompleteAutomationConnectionIntent"]
            token = complete["token"]["Value"]["attachmentsByRange"]["{0, 1}"]
            self.assertEqual(token["OutputUUID"], intents["HandleConfiguredAppIntent"]["UUID"], name)


if __name__ == "__main__":
    unittest.main()
