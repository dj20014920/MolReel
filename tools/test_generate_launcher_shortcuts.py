import json
import plistlib
import unittest

from generate_launcher_shortcuts import BUNDLED, MANIFEST, ROOT, UNSIGNED, WHITE_POINT, build, digest, visible_name
from shortcut_blocks import DECIDE_INTENT, NOTIFY_SEED


class LauncherShortcutTests(unittest.TestCase):
    def setUp(self):
        seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
        notif_seed = plistlib.loads(NOTIFY_SEED.read_bytes())
        self.apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
        self.workflows = build(seed, self.apps, notif_seed)

    def test_one_unified_shortcut_per_catalog_app(self):
        self.assertEqual(len(self.apps), 236)
        self.assertEqual(len(self.workflows), len(self.apps))
        self.assertEqual(len({visible_name(app) for app in self.apps}), len(self.apps))

    def test_each_graph_has_two_triggers_and_safe_branching_order(self):
        decide_id = f"app.reeldim.ios.{DECIDE_INTENT}"
        for app in self.apps:
            name = f"Launcher-{app['bundleId']}"
            graph = self.workflows[name]

            # Two triggers: App trigger first, Notification trigger second (no fixed Conditions).
            triggers = graph["WFWorkflowTriggers"]
            self.assertEqual([t["WFTriggerIdentifier"] for t in triggers],
                             ["WFAppInFocusTrigger", "WFNotificationTrigger"], name)
            self.assertEqual(triggers[0]["WFTriggerSerializedParameters"]["WFAppState"], "both", name)
            self.assertEqual(triggers[0]["WFTriggerSerializedParameters"]["WFSelectedApps"],
                             [{"BundleIdentifier": app["bundleId"], "Name": app["name"]}], name)
            self.assertEqual(triggers[1]["WFTriggerSerializedParameters"]["SelectedApps"],
                             [{"BundleIdentifier": app["bundleId"], "Name": app["name"]}], name)
            self.assertNotIn("Conditions", triggers[1]["WFTriggerSerializedParameters"], name)

            actions = graph["WFWorkflowActions"]
            ids = [a["WFWorkflowActionIdentifier"] for a in actions]
            self.assertEqual([i for i in ids if i.startswith("app.reeldim.")], [decide_id] * 4, name)
            self.assertFalse(any("brightness" in i.lower() or "getdevicedetails" in i.lower() for i in ids))
            self.assertEqual(ids.count("is.workflow.actions.getcurrentapp"), 2, name)
            self.assertEqual(ids.count("is.workflow.actions.delay"), 1, name)
            self.assertEqual(ids.count(WHITE_POINT), 5, name)

            decides = [a["WFWorkflowActionParameters"] for a in actions if a["WFWorkflowActionIdentifier"] == decide_id]
            self.assertEqual([d["event"] for d in decides], ["notify", "open", "close", "icon"], name)
            self.assertEqual([d["appId"] for d in decides], [app["bundleId"]] * 4, name)
            self.assertEqual(len({d["UUID"] for d in decides}), 4, name)

            # Outer If checks TriggerOutput(WFNotificationTrigger).App before ExtensionInput.
            conditions = [a["WFWorkflowActionParameters"] for a in actions
                          if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.conditional"
                          and a["WFWorkflowActionParameters"]["WFControlFlowMode"] == 0]
            self.assertEqual(len(conditions), 8, name)
            is_notify, has_input, same, open_undim, open_dim, open_still, close_undim, icon_dim = conditions

            self.assertEqual(is_notify["WFCondition"], 100, name)
            self.assertEqual(is_notify["WFInput"]["Variable"]["Value"]["Type"], "TriggerOutput", name)
            self.assertEqual(is_notify["WFInput"]["Variable"]["Value"]["Aggrandizements"][0]["PropertyName"], "App", name)

            # notify intent passes Title, Subtitle, Body only (no rawTrigger) and precedes has_input.
            notify_params = decides[0]
            self.assertIn("notifTitle", notify_params)
            self.assertIn("notifSubtitle", notify_params)
            self.assertIn("notifBody", notify_params)
            self.assertNotIn("rawTrigger", notify_params)
            self.assertLess(ids.index(decide_id), actions.index(
                next(a for a in actions if a["WFWorkflowActionParameters"].get("GroupingIdentifier") == has_input["GroupingIdentifier"])
            ), name)

            self.assertEqual(has_input["WFCondition"], 100, name)
            self.assertEqual(has_input["WFInput"]["Variable"]["Value"], {"Type": "ExtensionInput"}, name)

            # Number thresholds: open checks >= 2 before >= 1, close checks >= 2, icon checks >= 1.
            self.assertEqual((open_undim["WFCondition"], open_undim["WFNumberValue"]), (3, "2"), name)
            self.assertEqual((open_dim["WFCondition"], open_dim["WFNumberValue"]), (3, "1"), name)
            self.assertEqual((close_undim["WFCondition"], close_undim["WFNumberValue"]), (3, "2"), name)
            self.assertEqual((icon_dim["WFCondition"], icon_dim["WFNumberValue"]), (3, "1"), name)
            self.assertEqual(open_undim["WFInput"]["Variable"]["Value"]["OutputUUID"], decides[1]["UUID"], name)
            self.assertEqual(open_dim["WFInput"]["Variable"]["Value"]["OutputUUID"], decides[1]["UUID"], name)
            self.assertEqual(close_undim["WFInput"]["Variable"]["Value"]["OutputUUID"], decides[2]["UUID"], name)
            self.assertEqual(icon_dim["WFInput"]["Variable"]["Value"]["OutputUUID"], decides[3]["UUID"], name)

            wp_ops = [a["WFWorkflowActionParameters"] for a in actions if a["WFWorkflowActionIdentifier"] == WHITE_POINT]
            self.assertEqual([b.get("operation") for b in wp_ops], [None, "turn", "turn", None, "turn"], name)
            self.assertEqual([b.get("state") for b in wp_ops], [0, None, None, 0, None], name)

            # Icon branch always opens app after icon_dim.
            opens = [a["WFWorkflowActionParameters"] for a in actions if a["WFWorkflowActionIdentifier"] == "is.workflow.actions.openapp"]
            self.assertEqual([o["WFAppIdentifier"] for o in opens], [app["bundleId"]], name)

            # Balanced control flow groups (each has 0 opening and 2 closing).
            cf_counts = {}
            for a in actions:
                p = a["WFWorkflowActionParameters"]
                g = p.get("GroupingIdentifier")
                if g:
                    cf_counts.setdefault(g, []).append(p["WFControlFlowMode"])
            self.assertEqual(len(cf_counts), 8, name)
            for modes in cf_counts.values():
                self.assertEqual(modes[0], 0, name)
                self.assertEqual(modes[-1], 2, name)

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
