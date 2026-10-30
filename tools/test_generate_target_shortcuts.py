import json
import pathlib
import plistlib
import re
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

    def test_every_catalog_app_has_both_bound_automations(self):
        self.assertEqual(len(self.workflows), len(self.apps) * 2)
        for app in self.apps:
            for event in ("App", "Notification"):
                workflow = self.workflows[f"Target-{app['bundleId']}-{event}"]
                trigger = workflow["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]
                binding = trigger.get("WFSelectedApps", trigger.get("SelectedApps"))
                if event == "Notification":
                    # One shortcut: the app's banners dim, MolReel's own end-of-banner notification restores.
                    self.assertEqual([b["BundleIdentifier"] for b in binding], [app["bundleId"], "app.reeldim.ios"])
                    binding = binding[0]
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
            validates = {p["UUID"] for p in intents(workflow, "ValidateOperationIntent")}
            for entry in workflow["WFWorkflowActions"]:
                params = entry["WFWorkflowActionParameters"]
                if entry["WFWorkflowActionIdentifier"] != "is.workflow.actions.conditional":
                    if entry["WFWorkflowActionIdentifier"].endswith(".AcknowledgeOperationIntent"):
                        for frame in stack:
                            frame["acked"] = True
                    continue
                mode = params["WFControlFlowMode"]
                source = params.get("WFInput", {}).get("Variable", {}).get("Value", {}).get("OutputUUID")
                if mode == 0 and params.get("WFCondition") == 3 and source in validates:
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
            self.assertEqual(len(validates), 2, name)
            self.assertEqual(len(acks), 2, name)
            for ack, validate in zip(acks, validates):
                self.assertEqual(ack["validatedBrightness"]["Value"]["OutputUUID"], validate["UUID"], name)

    def test_inline_writes_start_from_the_begin_token(self):
        for name, workflow in self.workflows.items():
            begin_id = intents(workflow, "HandleConfiguredAppIntent")[0]["UUID"]
            validates = intents(workflow, "ValidateOperationIntent")
            acks = intents(workflow, "AcknowledgeOperationIntent")
            self.assertEqual(token_source(validates[0]), begin_id, name)
            self.assertEqual(token_source(acks[0]), begin_id, name)

    def test_banner_shortcut_never_waits_so_later_banners_are_not_queued(self):
        for name, workflow in self.workflows.items():
            for kind in ("WaitForNotificationWindowIntent", "EndNotificationWindowIntent"):
                self.assertEqual(intents(workflow, kind), [], name)

    def test_each_operation_writes_brightness_once(self):
        # iOS throttles quick repeated brightness writes, so a stepped fade would stall the next banner.
        for name, workflow in self.workflows.items():
            writes = [a["WFWorkflowActionParameters"] for a in workflow["WFWorkflowActions"]
                      if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.setbrightness"]
            validates = intents(workflow, "ValidateOperationIntent")
            self.assertEqual([w["WFBrightness"]["Value"]["OutputUUID"] for w in writes],
                             [v["UUID"] for v in validates], name)

    def test_every_app_gets_the_same_shortcut_with_only_the_app_swapped(self):
        # One template for all apps: strip the app's identity and the per-name UUIDs and nothing may differ.
        def shape(app, event):
            name = f"Target-{app['bundleId']}-{event}"
            dumped = json.dumps(self.workflows[name], sort_keys=True, ensure_ascii=False)
            for value, token in [(name, "<NAME>"), (app["bundleId"], "<APP>"), (app["name"], "<LABEL>")]:
                dumped = dumped.replace(json.dumps(value, ensure_ascii=False), json.dumps(token))
            return re.sub(r'"[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}"', '"<UUID>"', dumped)

        reference = next(a for a in self.apps if a["bundleId"] == "com.burbn.instagram")
        for event in ("App", "Notification"):
            expected = shape(reference, event)
            for app in self.apps:
                self.assertEqual(shape(app, event), expected, (app["bundleId"], event))

    def test_committed_unsigned_graphs_match_the_generator(self):
        # verify_automation_templates.py trusts these files when it checks the signed templates' freshness.
        for name, workflow in self.workflows.items():
            path = ROOT / f"shortcuts/generated/targets/{name}.unsigned.shortcut"
            self.assertEqual(path.read_bytes(), plistlib.dumps(workflow, sort_keys=True), name)

    def test_one_automation_opens_and_leaves_by_the_app_in_front(self):
        # iOS hands an "opened or closed" automation the same app either way; Get Current App tells them apart.
        for app in self.apps:
            workflow = self.workflows[f"Target-{app['bundleId']}-App"]
            trigger = workflow["WFWorkflowTriggers"][0]
            self.assertEqual(trigger["WFTriggerIdentifier"], "WFAppInFocusTrigger")
            self.assertEqual(trigger["WFTriggerSerializedParameters"]["WFAppState"], "both")
            self.assertIn("WFAppContentItem", workflow["WFWorkflowInputContentItemClasses"])
            first = next(a for a in workflow["WFWorkflowActions"]
                         if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.getcurrentapp")
            begin = intents(workflow, "HandleConfiguredAppIntent")[0]
            self.assertEqual(begin["event"], "app")
            self.assertEqual(begin["frontApp"]["Value"]["attachmentsByRange"]["{0, 1}"]["OutputUUID"],
                             first["WFWorkflowActionParameters"]["UUID"])
            self.assertEqual(begin["triggerApp"]["Value"]["attachmentsByRange"]["{0, 1}"], {"Type": "ExtensionInput"})

    def test_each_run_reads_the_brightness_once(self):
        # Shortcuts delays "Get Device Details" 1, 2, 4 … 30 s after 5 quick runs; a second read per run doubled that.
        for name, workflow in self.workflows.items():
            reads = [a for a in workflow["WFWorkflowActions"]
                     if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.getdevicedetails"]
            self.assertEqual(len(reads), 1, name)

    def test_banner_time_counts_from_the_shortcut_start(self):
        # MolReel can start 1.1 s after the banner shortcut; the start time travels with the begin call.
        for name, workflow in self.workflows.items():
            first = workflow["WFWorkflowActions"][0]
            begin = intents(workflow, "HandleConfiguredAppIntent")[0]
            if name.endswith("-Notification"):
                self.assertEqual(first["WFWorkflowActionIdentifier"], "is.workflow.actions.date", name)
                self.assertEqual(first["WFWorkflowActionParameters"]["WFDateActionMode"], "Current Date", name)
                self.assertEqual(begin["startedAt"]["WFSerializationType"], "WFTextTokenString", name)
                self.assertEqual(token_source({"token": begin["startedAt"]}),
                                 first["WFWorkflowActionParameters"]["UUID"], name)
            else:
                self.assertNotIn("startedAt", begin, name)

    def test_writes_are_not_followed_by_a_wait(self):
        # iOS runs one copy of an automation at a time: a wait holds the next banner's run.
        for name, workflow in self.workflows.items():
            kinds = [a["WFWorkflowActionIdentifier"] for a in workflow["WFWorkflowActions"]]
            self.assertNotIn("is.workflow.actions.delay", kinds, name)

    def test_target_completion_receives_the_begin_token(self):
        for name, workflow in self.workflows.items():
            begin_id = intents(workflow, "HandleConfiguredAppIntent")[0]["UUID"]
            complete = intents(workflow, "CompleteAutomationConnectionIntent")[0]
            self.assertEqual(token_source(complete), begin_id, name)


if __name__ == "__main__":
    unittest.main()
