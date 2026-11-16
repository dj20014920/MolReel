import json
import plistlib
import unittest

from generate_launcher_shortcuts import BUNDLED, MANIFEST, ROOT, UNSIGNED, WHITE_POINT, build, digest, visible_name
from generate_shortcuts import identifier


class LauncherShortcutTests(unittest.TestCase):
    def setUp(self):
        seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
        self.apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
        self.workflows = build(seed, self.apps)

    def test_one_shortcut_per_catalog_app(self):
        self.assertEqual(len(self.apps), 199)
        self.assertEqual(len(self.workflows), len(self.apps))
        self.assertEqual(len({visible_name(app) for app in self.apps}), len(self.apps))

    def test_each_graph_asks_molreel_before_every_turn_on_and_never_before_turn_off(self):
        ask = "app.reeldim.ios.DimSwitchIntent"
        for app in self.apps:
            name = f"Launcher-{app['bundleId']}"
            graph = self.workflows[name]
            actions = graph["WFWorkflowActions"]
            self.assertEqual(len(actions), 22, name)
            ids = [a["WFWorkflowActionIdentifier"] for a in actions]
            self.assertNotIn("app.reeldim.ios.WhitePointIntent", ids)
            self.assertEqual([i for i in ids if i.startswith("app.reeldim.")], [ask, ask], name)
            self.assertFalse(any("brightness" in i.lower() or "getdevicedetails" in i.lower() for i in ids))
            self.assertEqual(ids.count("is.workflow.actions.getcurrentapp"), 2)
            self.assertEqual(ids.count("is.workflow.actions.delay"), 1)
            self.assertEqual(ids.count(WHITE_POINT), 4)
            branches = [a["WFWorkflowActionParameters"] for a in actions
                        if a["WFWorkflowActionIdentifier"] == WHITE_POINT]
            self.assertEqual([b.get("operation") for b in branches], ["turn", "turn", None, "turn"])
            self.assertEqual([b.get("state") for b in branches], [None, None, 0, None])

            trigger = graph["WFWorkflowTriggers"][0]["WFTriggerSerializedParameters"]
            self.assertEqual(trigger["WFAppState"], "both")
            self.assertEqual(trigger["WFSelectedApps"],
                             [{"BundleIdentifier": app["bundleId"], "Name": app["name"]}])

            # Both questions name this app and have their own output.
            asks = [a["WFWorkflowActionParameters"] for a in actions if a["WFWorkflowActionIdentifier"] == ask]
            self.assertEqual([q["appId"] for q in asks], [app["bundleId"]] * 2, name)
            self.assertEqual(len({q["UUID"] for q in asks}), 2, name)
            for q in asks:
                self.assertEqual(q["AppIntentDescriptor"]["AppIntentIdentifier"], "DimSwitchIntent")

            # Each question is followed by an "answer >= 1" check on its own output, then the first turn-on.
            conditions = [a["WFWorkflowActionParameters"] for a in actions
                          if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.conditional"
                          and a["WFWorkflowActionParameters"]["WFControlFlowMode"] == 0]
            self.assertEqual(len(conditions), 5, name)
            has_input, same, dim_auto, still, dim_icon = conditions
            self.assertEqual(has_input["WFCondition"], 100)
            self.assertEqual(has_input["WFInput"]["Variable"]["Value"], {"Type": "ExtensionInput"})
            for dim, q in ((dim_auto, asks[0]), (dim_icon, asks[1])):
                self.assertEqual((dim["WFCondition"], dim["WFNumberValue"]), (3, "1"), name)
                self.assertEqual(dim["WFInput"]["Variable"]["Value"]["OutputUUID"], q["UUID"], name)
            kinds = [a["WFWorkflowActionIdentifier"] + str(a["WFWorkflowActionParameters"].get("WFControlFlowMode", ""))
                     for a in actions]
            ask_at = [i for i, a in enumerate(actions) if a["WFWorkflowActionIdentifier"] == ask]
            for i in ask_at:
                self.assertEqual(kinds[i + 1], "is.workflow.actions.conditional0", name)
                self.assertEqual(ids[i + 2], WHITE_POINT, name)
            # The turn-off branch sits between its Otherwise and End with no question inside it.
            off = ids.index(WHITE_POINT, ask_at[0] + 3)
            while actions[off]["WFWorkflowActionParameters"].get("state") != 0:
                off = ids.index(WHITE_POINT, off + 1)
            self.assertFalse(any(ask_at[0] < i < off for i in ask_at[1:]), name)
            self.assertLess(ask_at[0], off)
            self.assertLess(off, ask_at[1])

            outputs = []
            for condition in (same, still):  # first check, then the re-check after the wait
                table = condition["WFConditions"]
                self.assertEqual(table["WFSerializationType"], "WFContentPredicateTableTemplate")
                rows = table["Value"]["WFActionParameterFilterTemplates"]
                self.assertEqual(len(rows), 1, name)
                self.assertEqual(rows[0]["WFCondition"], 4, name)
                self.assertEqual(rows[0]["WFApp"],
                                 {"BundleIdentifier": app["bundleId"], "Name": app["name"]}, name)
                self.assertNotIn("WFConditionalActionString", rows[0], name)
                self.assertNotIn("WFSelectedApp", rows[0], name)
                self.assertEqual(rows[0]["WFInput"]["Type"], "Variable")
                outputs.append(rows[0]["WFInput"]["Variable"]["Value"]["OutputUUID"])
            # Each check reads its own "current app", in order; the re-check never turns the filter off.
            fronts = [a["WFWorkflowActionParameters"]["UUID"] for a in actions
                      if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.getcurrentapp"]
            self.assertEqual(outputs, fronts, name)
            self.assertLess(ids.index("is.workflow.actions.delay"), ids.index("is.workflow.actions.getcurrentapp", 2))

            opens = [a["WFWorkflowActionParameters"] for a in actions
                     if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.openapp"]
            self.assertEqual([o["WFAppIdentifier"] for o in opens], [app["bundleId"]])
            self.assertEqual(opens[0]["WFSelectedApp"],
                             {"BundleIdentifier": app["bundleId"], "Name": app["name"]})
            # The icon branch always opens the app, whatever MolReel answered.
            self.assertGreater(ids.index("is.workflow.actions.openapp"), ask_at[1] + 3)

    def test_bundle_sources_and_manifest_match_the_catalog_one_to_one(self):
        names = set(self.workflows)
        self.assertEqual({path.name for path in BUNDLED.iterdir()}, {f"{n}.shortcut" for n in names})
        self.assertEqual({path.name for path in UNSIGNED.iterdir()}, {f"{n}.unsigned.shortcut" for n in names})
        manifest = json.loads(MANIFEST.read_text())
        self.assertEqual(set(manifest), names)
        for name, workflow in self.workflows.items():
            data = plistlib.dumps(workflow, sort_keys=True)
            self.assertEqual((UNSIGNED / f"{name}.unsigned.shortcut").read_bytes(), data, f"Regenerate {name}")
            self.assertEqual(manifest[name], digest(data), f"Re-sign {name}")
            self.assertTrue((BUNDLED / f"{name}.shortcut").read_bytes().startswith(b"AEA1"), f"Unsigned {name}")

    def test_unique_ids_per_app(self):
        ids = [node["WFWorkflowActionParameters"].get("UUID")
               for graph in self.workflows.values() for node in graph["WFWorkflowActions"]]
        ids = [i for i in ids if i]
        self.assertEqual(len(ids), len(set(ids)))

if __name__ == "__main__":
    unittest.main()
