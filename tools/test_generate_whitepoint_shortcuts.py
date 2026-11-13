import json
import plistlib
import unittest

from generate_whitepoint_shortcuts import ROOT, WHITE_POINT_ACTION, build


class WhitePointShortcutsTests(unittest.TestCase):
    def setUp(self):
        seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
        apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
        self.workflows = build(seed, apps)

    def test_only_three_graphs_and_one_app_call_each(self):
        self.assertEqual(len(self.workflows), 3)
        for name, graph in self.workflows.items():
            actions = graph["WFWorkflowActions"]
            ids = [a["WFWorkflowActionIdentifier"] for a in actions]
            self.assertEqual(ids.count("app.reeldim.ios.WhitePointIntent"), 1, name)
            self.assertFalse(any("brightness" in i.lower() or "getdevicedetails" in i.lower() for i in ids))
            branches = [a["WFWorkflowActionParameters"] for a in actions if a["WFWorkflowActionIdentifier"] == WHITE_POINT_ACTION]
            self.assertEqual([a.get("operation") for a in branches], ["turn", None])
            self.assertEqual([a.get("state") for a in branches], [None, 0])
            conditions = [a["WFWorkflowActionParameters"] for a in actions
                          if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.conditional"
                          and a["WFWorkflowActionParameters"]["WFControlFlowMode"] == 0]
            self.assertEqual([a["WFNumberValue"] for a in conditions], ["1", "0"])
            self.assertEqual([a["WFCondition"] for a in conditions], [3, 3])
            self.assertEqual(len(actions), 8 if name.endswith("Wake") else 9)
            trigger = graph["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]
            selected = trigger.get("WFSelectedApps", trigger.get("SelectedApps"))
            expected_app = "app.reeldim.ios" if name.endswith("Wake") else "com.burbn.instagram"
            self.assertEqual([app["BundleIdentifier"] for app in selected], [expected_app])

    def test_notification_passes_source_date_and_foreground(self):
        actions = self.workflows["MolReel-WP-Notifications"]["WFWorkflowActions"]
        self.assertEqual(actions[0]["WFWorkflowActionIdentifier"], "is.workflow.actions.getcurrentapp")
        params = actions[1]["WFWorkflowActionParameters"]
        for field, property_name in [("triggerApp", "App"), ("notificationDate", "Date")]:
            token = params[field]["Value"]["attachmentsByRange"]["{0, 1}"]
            self.assertEqual(token["TriggerIdentifier"], "WFNotificationTrigger")
            self.assertEqual(token["Aggrandizements"][0]["PropertyName"], property_name)
        front = params["frontApp"]["Value"]["attachmentsByRange"]["{0, 1}"]
        self.assertEqual(front["OutputUUID"], actions[0]["WFWorkflowActionParameters"]["UUID"])

    def test_restore_is_triggered_only_by_molreel(self):
        trigger = self.workflows["MolReel-WP-Wake"]["WFWorkflowTriggers"][0]
        self.assertEqual([a["BundleIdentifier"] for a in trigger["WFTriggerSerializedParameters"]["SelectedApps"]], ["app.reeldim.ios"])


if __name__ == "__main__":
    unittest.main()
