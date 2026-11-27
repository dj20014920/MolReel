import pathlib
import plistlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import generate_home_shortcuts as home  # noqa: E402
from generate_shortcuts import ROOT  # noqa: E402

SEED = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())


class HomeShortcuts(unittest.TestCase):
    def setUp(self):
        self.built = home.build(SEED)

    def test_one_trigger_each_with_no_place(self):
        expected = {"Home-Leave": "WFLeaveLocationTrigger", "Home-Arrive": "WFArriveLocationTrigger",
                    "Home-Leave-Silent": "WFLeaveLocationTrigger", "Home-Arrive-Silent": "WFArriveLocationTrigger"}
        for name, trigger in expected.items():
            triggers = self.built[name]["WFWorkflowTriggers"]
            self.assertEqual([t["WFTriggerIdentifier"] for t in triggers], [trigger])
            # The user's home is never baked into a file every user receives.
            self.assertEqual(triggers[0]["WFTriggerSerializedParameters"], {})

    def test_volume_is_read_then_asked_then_set_only_on_an_answer(self):
        for name, (_, intent, mode_intent, _on, silent) in home.SHORTCUTS.items():
            actions = self.built[name]["WFWorkflowActions"]
            kinds = [a["WFWorkflowActionIdentifier"] for a in actions]
            tail = (["is.workflow.actions.conditional", "is.workflow.actions.conditional", home.SILENT_MODE,
                     "is.workflow.actions.conditional"] if silent else [])
            self.assertEqual(kinds, [
                "is.workflow.actions.getdevicedetails", f"app.reeldim.ios.{intent}",
                "is.workflow.actions.conditional", "is.workflow.actions.setvolume",
                "is.workflow.actions.conditional",
                f"app.reeldim.ios.{mode_intent}",
                "is.workflow.actions.conditional", "is.workflow.actions.dnd.set",
                *tail, "is.workflow.actions.conditional"])
            self.assertEqual(actions[0]["WFWorkflowActionParameters"]["WFDeviceDetail"], "Current Volume")
            # "greater than or equal to 0": MolReel's -1 means leave the sound alone.
            gate = actions[2]["WFWorkflowActionParameters"]
            self.assertEqual((gate["WFCondition"], gate["WFNumberValue"]), (3, "0"))
            asked = actions[1]["WFWorkflowActionParameters"]
            self.assertEqual(asked["volume"]["Value"]["OutputUUID"], actions[0]["WFWorkflowActionParameters"]["UUID"])
            self.assertEqual(actions[3]["WFWorkflowActionParameters"]["WFVolume"]["Value"]["OutputUUID"], asked["UUID"])

    def test_do_not_disturb_follows_the_phone_mode_answer(self):
        for name, (_, _intent, _mode_intent, on, _silent) in home.SHORTCUTS.items():
            actions = self.built[name]["WFWorkflowActions"]
            gate = actions[6]["WFWorkflowActionParameters"]
            # Code 2 is Do Not Disturb; 0 (leave the mode alone) and 1 (silent mode) must not reach this branch.
            self.assertEqual((gate["WFCondition"], gate["WFNumberValue"]), (3, "2"))
            self.assertEqual(gate["WFInput"]["Variable"]["Value"]["OutputUUID"], actions[5]["WFWorkflowActionParameters"]["UUID"])
            dnd = actions[7]["WFWorkflowActionParameters"]
            self.assertEqual(dnd["Enabled"], on)
            self.assertEqual(dnd.get("AssertionType"), "Turned Off" if on else None)

    def test_silent_mode_runs_only_for_code_one_and_only_in_the_silent_pair(self):
        for name, (_, _intent, _mode_intent, on, silent) in home.SHORTCUTS.items():
            actions = self.built[name]["WFWorkflowActions"]
            found = [a for a in actions if a["WFWorkflowActionIdentifier"] == home.SILENT_MODE]
            self.assertEqual(len(found), 1 if silent else 0, name)
            if not silent:
                continue
            # Otherwise-branch of the Do Not Disturb test, so code 2 never also sets silent mode.
            self.assertEqual(actions[8]["WFWorkflowActionParameters"]["WFControlFlowMode"], 1)
            gate = actions[9]["WFWorkflowActionParameters"]
            self.assertEqual((gate["WFCondition"], gate["WFNumberValue"]), (3, "1"))
            parameters = found[0]["WFWorkflowActionParameters"]
            self.assertEqual(parameters.get("operation"), "turn" if on else None)
            self.assertEqual(parameters.get("state"), None if on else 0)
            self.assertEqual(parameters["AppIntentDescriptor"]["AppIntentIdentifier"], "SetSilentModeAction")

    def test_names_and_ids_are_stable(self):
        again = home.build(SEED)
        self.assertEqual(self.built, again)
        self.assertEqual(self.built["Home-Leave"]["WFWorkflowName"], "Home-Leave")


if __name__ == "__main__":
    unittest.main()
