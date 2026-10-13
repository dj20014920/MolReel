import copy
import pathlib
import plistlib
import unittest

from tools.generate_shortcuts import build


class ShortcutTemplateTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.seed = plistlib.loads((pathlib.Path(__file__).resolve().parents[1] / "shortcuts/seeds/instagram-notification.wflow").read_bytes())

    def test_deterministic_three_workflows_without_seed_mutation(self):
        original = copy.deepcopy(self.seed)
        first = build(self.seed, "verified phrase")
        self.assertEqual(first, build(self.seed, "verified phrase"))
        self.assertEqual(self.seed, original)
        self.assertEqual(set(first), {"ReelDim-A-Notification", "ReelDim-B-Entry", "ReelDim-C-Restore"})

    def test_only_instagram_and_verified_message_filter(self):
        workflows = build(self.seed, "verified phrase")
        a = workflows["ReelDim-A-Notification"]
        params = a["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]
        self.assertEqual(params["SelectedApps"]["BundleIdentifier"], "com.burbn.instagram")
        filters = params["Conditions"]["Value"]["WFActionParameterFilterTemplates"]
        self.assertEqual(filters, [{"Property": "Body", "Operator": 0, "Values": {"Body": "verified phrase"}, "Removable": True}])
        self.assertEqual(len(a["WFWorkflowActions"]), 1)
        for name, state in [("ReelDim-B-Entry", "opened"), ("ReelDim-C-Restore", "closed")]:
            trigger = workflows[name]["WFWorkflowTriggers"][0]
            self.assertEqual(trigger["WFTriggerIdentifier"], "WFAppInFocusTrigger")
            self.assertEqual(trigger["WFTriggerSerializedParameters"]["WFAppState"], state)
            self.assertEqual(trigger["WFTriggerSerializedParameters"]["WFSelectedApps"], params["SelectedApps"])

    def test_entry_actions_match_native_iphone_wiring(self):
        path = pathlib.Path(__file__).resolve().parents[1] / "shortcuts/seeds/instagram-entry.wflow"
        native = plistlib.loads(path.read_bytes())["WFWorkflowActions"]
        generated = build(self.seed, "phrase")["ReelDim-B-Entry"]["WFWorkflowActions"]
        self.assertEqual(len(generated), len(native))
        for actual, expected in zip(generated, native):
            for node in (actual, expected):
                p = node["WFWorkflowActionParameters"]
                if p.get("WFControlFlowMode") == 2:
                    self.assertIn("UUID", p)
                    del p["UUID"]  # Native editor assigns random IDs; publisher assigns stable IDs.
            self.assertEqual(actual, expected)

    def test_rejects_empty_notification_filter(self):
        for phrase in ["", "   ", "\n"]:
            with self.assertRaises(ValueError): build(self.seed, phrase)

    def test_rejects_unrelated_app_and_intent_bundle(self):
        seed = copy.deepcopy(self.seed)
        seed["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]["SelectedApps"]["BundleIdentifier"] = "other.app"
        with self.assertRaises(ValueError): build(seed, "phrase")
        seed = copy.deepcopy(self.seed)
        seed["WFWorkflowActions"][0]["WFWorkflowActionParameters"]["AppIntentDescriptor"]["BundleIdentifier"] = "other.app"
        with self.assertRaises(ValueError): build(seed, "phrase")

    def test_references_only_preceding_outputs_and_balanced_guards(self):
        def references(value):
            if isinstance(value, dict):
                if "OutputUUID" in value: yield value["OutputUUID"]
                for v in value.values(): yield from references(v)
            elif isinstance(value, list):
                for v in value: yield from references(v)
        all_ids = set()
        for workflow in build(self.seed, "phrase").values():
            known, guards = set(), []
            for node in workflow["WFWorkflowActions"]:
                kind, p = node["WFWorkflowActionIdentifier"], node["WFWorkflowActionParameters"]
                self.assertLessEqual(set(references(p)), known)
                if kind.endswith(".conditional"):
                    if p["WFControlFlowMode"] == 0: guards.append(p["GroupingIdentifier"])
                    else: self.assertEqual(guards.pop(), p["GroupingIdentifier"])
                if kind.endswith(".setbrightness"):
                    self.assertGreaterEqual(len(guards), 2)
                if "UUID" in p:
                    self.assertNotIn(p["UUID"], all_ids)
                    all_ids.add(p["UUID"])
                    known.add(p["UUID"])
            self.assertEqual(guards, [])

    def test_maximum_two_validated_writes_and_fresh_ack_readings(self):
        for name, workflow in build(self.seed, "phrase").items():
            if name.endswith("Notification"): continue
            nodes = workflow["WFWorkflowActions"]
            kinds = [n["WFWorkflowActionIdentifier"] for n in nodes]
            self.assertEqual(kinds.count("is.workflow.actions.setbrightness"), 2)
            self.assertEqual(kinds.count("app.reeldim.ios.ValidateOperationIntent"), 2)
            self.assertEqual(kinds.count("app.reeldim.ios.AcknowledgeOperationIntent"), 2)
            for i, node in enumerate(nodes):
                kind, p = node["WFWorkflowActionIdentifier"], node["WFWorkflowActionParameters"]
                if kind.endswith(".setbrightness"):
                    guard = nodes[i - 1]["WFWorkflowActionParameters"]
                    self.assertEqual((guard["WFCondition"], guard["WFNumberValue"]), (3, "0"))
                    self.assertEqual(p["WFBrightness"], guard["WFInput"]["Variable"])
                    self.assertEqual(kinds[i + 1], "is.workflow.actions.delay")
                    self.assertEqual(kinds[i + 2], "is.workflow.actions.getdevicedetails")
                    self.assertEqual(kinds[i + 3], "app.reeldim.ios.AcknowledgeOperationIntent")
                if kind.endswith("AcknowledgeOperationIntent"):
                    self.assertEqual(p["observedBrightness"]["Value"]["OutputUUID"], nodes[i - 1]["WFWorkflowActionParameters"]["UUID"])
                if "token" in p:
                    self.assertEqual(p["token"]["WFSerializationType"], "WFTextTokenString")
                    self.assertEqual(p["token"]["Value"]["string"], "\ufffc")
                    self.assertEqual(set(p["token"]["Value"]["attachmentsByRange"]), {"{0, 1}"})
                if "currentBrightness" in p or "observedBrightness" in p:
                    self.assertEqual(p["brightnessUnit"], "fraction")


if __name__ == "__main__": unittest.main()
