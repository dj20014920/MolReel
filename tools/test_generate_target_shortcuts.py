import json
import pathlib
import plistlib
import re
import sys
import unittest
import tempfile
from unittest import mock

import generate_target_shortcuts as generator

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from generate_target_shortcuts import MOLREEL, ROOT, build, build_global


def intents(workflow, suffix):
    return [a["WFWorkflowActionParameters"] for a in workflow["WFWorkflowActions"]
            if a["WFWorkflowActionIdentifier"].endswith("." + suffix)]


def source(value):
    return value["Value"]["OutputUUID"]


def app_actions(workflow):
    return [a for a in workflow["WFWorkflowActions"] if a["WFWorkflowActionIdentifier"].startswith("app.reeldim.ios.")]


def kind(entry):
    return entry["WFWorkflowActionIdentifier"].rsplit(".", 1)[-1]


class LevelGraphTests(unittest.TestCase):
    def setUp(self):
        seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
        self.apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
        self.workflows = build(seed, self.apps)
        self.global_workflows = build_global(seed, self.apps)
        self.all_workflows = {**self.workflows, **self.global_workflows}

    def test_every_catalog_app_has_one_bound_automation(self):
        self.assertEqual(len(self.workflows), len(self.apps))
        for app in self.apps:
            workflow = self.workflows[f"Target-{app['bundleId']}-Notification"]
            trigger = workflow["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]
            binding = trigger["SelectedApps"]
            self.assertEqual([b["BundleIdentifier"] for b in binding], [app["bundleId"]])
            self.assertNotIn("TeamIdentifier", binding[0])

    def test_no_shared_helper_shortcut_remains(self):
        self.assertNotIn("MolReel", self.workflows)
        for name, workflow in self.all_workflows.items():
            self.assertEqual([a for a in workflow["WFWorkflowActions"]
                              if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.runworkflow"], [], name)

    def test_conditionals_are_well_nested(self):
        for name, workflow in self.all_workflows.items():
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
        for name, workflow in self.all_workflows.items():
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

    def test_every_workflow_calls_only_the_level_intents(self):
        expected = {
            "ReelDim-C-Banner": {"WaitForBannerRestoreIntent", "EndBannerBrightnessIntent", "SettleBrightnessIntent"},
            "ReelDim-B-Notifications": {"CheckNotificationTargetIntent", "BeginBrightnessIntent", "SettleBrightnessIntent"},
        }
        for name, workflow in self.all_workflows.items():
            kinds = {kind(a) for a in app_actions(workflow)}
            self.assertEqual(kinds, expected.get(name, {"BeginBrightnessIntent", "SettleBrightnessIntent"}), name)

    def test_writes_follow_the_levels_the_app_hands_back(self):
        # read → decide (level) → write → settle (next level) → write → settle. Nothing else decides a brightness.
        for name, workflow in self.all_workflows.items():
            decide = [a for a in app_actions(workflow) if kind(a) in ("BeginBrightnessIntent", "EndBannerBrightnessIntent")]
            settles = [a["WFWorkflowActionParameters"] for a in app_actions(workflow) if kind(a) == "SettleBrightnessIntent"]
            writes = [a["WFWorkflowActionParameters"] for a in workflow["WFWorkflowActions"]
                      if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.setbrightness"]
            self.assertEqual(len(decide), 1, name)
            self.assertEqual(len(writes), 2, name)
            self.assertEqual(len(settles), 2, name)
            self.assertEqual(source(writes[0]["WFBrightness"]), decide[0]["WFWorkflowActionParameters"]["UUID"], name)
            self.assertEqual(source(writes[1]["WFBrightness"]), settles[0]["UUID"], name)
            # Each report names the level just written.
            self.assertEqual(source(settles[0]["level"]), source(writes[0]["WFBrightness"]), name)
            self.assertEqual(source(settles[1]["level"]), source(writes[1]["WFBrightness"]), name)

    def test_each_write_is_guarded_by_its_level_and_reported_inside_the_guard(self):
        for name, workflow in self.all_workflows.items():
            stack = []
            for entry in workflow["WFWorkflowActions"]:
                params = entry["WFWorkflowActionParameters"]
                ident = entry["WFWorkflowActionIdentifier"]
                if ident == "is.workflow.actions.conditional":
                    if params["WFControlFlowMode"] == 0:
                        # WFCondition 3 is "is greater than or equal to": MolReel answers -1, never 0, for "nothing".
                        self.assertEqual(params["WFCondition"], 3, name)
                        self.assertEqual(params["WFNumberValue"], "0", name)
                        stack.append(params["WFInput"]["Variable"]["Value"]["OutputUUID"])
                    else:
                        stack.pop()
                elif ident == "is.workflow.actions.setbrightness":
                    self.assertIn(source(params["WFBrightness"]), stack, (name, "write outside its level guard"))
                elif ident.endswith(".SettleBrightnessIntent"):
                    self.assertIn(source(params["level"]), stack, (name, "report outside its level guard"))

    def test_banner_shortcut_names_its_app_and_event(self):
        for app in self.apps:
            workflow = self.workflows[f"Target-{app['bundleId']}-Notification"]
            begin = intents(workflow, "BeginBrightnessIntent")[0]
            self.assertEqual(begin["appId"], app["bundleId"])
            self.assertEqual(begin["event"], "notification")
            self.assertNotIn("startedAt", begin)
            self.assertNotIn("handlesBannerEnd", begin)
            # Captured from an actual iOS 27.2 editor export; ExtensionInput/attachment imports blank.
            native = json.loads((ROOT / "shortcuts/seeds/notification-date-variable.json").read_text())
            self.assertEqual(begin["notificationDate"], native)

    def test_every_app_gets_the_same_shortcut_with_only_the_app_swapped(self):
        # One template for all apps: strip the app's identity and the per-name UUIDs and nothing may differ.
        def shape(app):
            name = f"Target-{app['bundleId']}-Notification"
            dumped = json.dumps(self.workflows[name], sort_keys=True, ensure_ascii=False)
            for value, token in [(name, "<NAME>"), (app["bundleId"], "<APP>"), (app["name"], "<LABEL>")]:
                dumped = dumped.replace(json.dumps(value, ensure_ascii=False), json.dumps(token))
            return re.sub(r'"[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}"', '"<UUID>"', dumped)

        reference = next(a for a in self.apps if a["bundleId"] == "com.burbn.instagram")
        expected = shape(reference)
        for app in self.apps:
            self.assertEqual(shape(app), expected, app["bundleId"])

    def test_global_app_trigger_covers_every_catalog_app(self):
        workflow = self.global_workflows["ReelDim-A-Apps"]
        trigger = workflow["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]
        self.assertEqual(trigger["WFAppState"], "both")
        self.assertEqual([a["BundleIdentifier"] for a in trigger["WFSelectedApps"]],
                         [a["bundleId"] for a in self.apps])
        begin = intents(workflow, "BeginBrightnessIntent")[0]
        self.assertEqual(begin["appId"], "*")
        self.assertEqual(begin["event"], "app")

    def test_app_filter_never_shrinks_the_global_app_trigger(self):
        with tempfile.TemporaryDirectory() as directory, \
             mock.patch.object(sys, "argv", ["generate_target_shortcuts.py", "--app", "com.burbn.instagram"]), \
             mock.patch.object(generator, "SIGNED_MANIFEST", pathlib.Path(directory) / "manifest.json"), \
             mock.patch.object(generator, "build", return_value={}) as targets, \
             mock.patch.object(generator, "build_global", return_value={}) as globals_:
            generator.main()
        self.assertEqual([app["bundleId"] for app in targets.call_args.args[1]], ["com.burbn.instagram"])
        self.assertEqual(globals_.call_args.args[1], self.apps)

    def test_common_b_covers_the_catalog_and_reads_only_selected_notifications(self):
        workflow = self.global_workflows["ReelDim-B-Notifications"]
        selected = workflow["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]["SelectedApps"]
        self.assertEqual([app["BundleIdentifier"] for app in selected], [app["bundleId"] for app in self.apps])
        self.assertNotIn(MOLREEL["BundleIdentifier"], [app["BundleIdentifier"] for app in selected])
        actions = workflow["WFWorkflowActions"]
        self.assertEqual(kind(actions[0]), "CheckNotificationTargetIntent")
        self.assertEqual(actions[1]["WFWorkflowActionIdentifier"], "is.workflow.actions.conditional")
        self.assertEqual(actions[2]["WFWorkflowActionIdentifier"], "is.workflow.actions.getdevicedetails")
        begin = intents(workflow, "BeginBrightnessIntent")[0]
        self.assertEqual((begin["appId"], begin["event"]), ("*", "notification"))
        self.assertNotIn("frontApp", begin)
        source = begin["triggerApp"]["Value"]["attachmentsByRange"]["{0, 1}"]
        self.assertEqual(source, {"Type": "TriggerOutput", "TriggerIdentifier": "WFNotificationTrigger",
                                 "Aggrandizements": [{"Type": "WFPropertyVariableAggrandizement", "PropertyName": "App"}]})
        self.assertEqual(actions[0]["WFWorkflowActionParameters"]["triggerApp"], begin["triggerApp"])
        self.assertEqual(begin["notificationDate"], json.loads((ROOT / "shortcuts/seeds/notification-date-variable.json").read_text()))
        self.assertEqual(len(self.global_workflows), 3)

    def test_banner_end_receives_only_molreel(self):
        workflow = self.global_workflows["ReelDim-C-Banner"]
        trigger = workflow["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]
        self.assertEqual([a["BundleIdentifier"] for a in trigger["SelectedApps"]], [MOLREEL["BundleIdentifier"]])
        self.assertEqual(len(intents(workflow, "EndBannerBrightnessIntent")), 1)

    def test_each_run_reads_the_brightness_once_and_never_waits(self):
        # Shortcuts delays "Get Device Details" 1, 2, 4 ... 30 s after 5 quick runs; a second read per run doubled that.
        # B never holds. Only C waits, before the one independent brightness read.
        for name, workflow in self.all_workflows.items():
            kinds = [a["WFWorkflowActionIdentifier"] for a in workflow["WFWorkflowActions"]]
            self.assertEqual(kinds.count("is.workflow.actions.getdevicedetails"), 1, name)
            self.assertNotIn("is.workflow.actions.delay", kinds, name)
            self.assertNotIn("is.workflow.actions.date", kinds, name)

    def test_the_graphs_stay_short(self):
        for name, workflow in self.all_workflows.items():
            limit = {"ReelDim-C-Banner": 13, "ReelDim-B-Notifications": 14}.get(name, 11)
            self.assertLessEqual(len(workflow["WFWorkflowActions"]), limit, name)

    def test_only_c_waits_and_reads_brightness_after_waiting(self):
        workflow = self.global_workflows["ReelDim-C-Banner"]
        actions = workflow["WFWorkflowActions"]
        self.assertEqual(kind(actions[0]), "WaitForBannerRestoreIntent")
        self.assertEqual(actions[1]["WFWorkflowActionIdentifier"], "is.workflow.actions.conditional")
        self.assertEqual(actions[2]["WFWorkflowActionIdentifier"], "is.workflow.actions.getdevicedetails")
        self.assertEqual(kind(actions[3]), "EndBannerBrightnessIntent")
        for name, other in self.all_workflows.items():
            if name != "ReelDim-C-Banner":
                self.assertEqual(intents(other, "WaitForBannerRestoreIntent"), [], name)

    def test_committed_unsigned_graphs_match_the_generator(self):
        # verify_automation_templates.py trusts these files when it checks the signed templates' freshness.
        for name, workflow in self.all_workflows.items():
            path = ROOT / f"shortcuts/generated/targets/{name}.unsigned.shortcut"
            self.assertEqual(path.read_bytes(), plistlib.dumps(workflow, sort_keys=True), name)

    def test_each_app_has_only_its_notification_automation(self):
        for app in self.apps:
            self.assertIn(f"Target-{app['bundleId']}-Notification", self.workflows)
            self.assertNotIn(f"Target-{app['bundleId']}-App", self.workflows)


if __name__ == "__main__":
    unittest.main()
