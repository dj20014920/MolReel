import hashlib
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from verify_automation_templates import (
    HOME_NAMES,
    missing_home_templates,
    missing_launcher_templates,
    missing_templates,
    stale_home_templates,
    stale_launcher_templates,
    stale_templates,
)


class AutomationResourceTests(unittest.TestCase):
    def test_absent_legacy_and_app_templates_block_the_candidate(self):
        with tempfile.TemporaryDirectory() as folder:
            missing = missing_templates(pathlib.Path(folder), [{"bundleId": "test.app"}])
            self.assertIn("ReelDim-A-Notification", missing)
            self.assertIn("Target-test.app-Notification", missing)
            self.assertIn("ReelDim-A-Apps", missing)
            self.assertIn("ReelDim-C-Banner", missing)
            self.assertIn("ReelDim-B-Notifications", missing)
            self.assertEqual(len(missing), 8)

    def test_unsigned_resource_is_rejected_even_when_the_file_exists(self):
        with tempfile.TemporaryDirectory() as folder:
            directory = pathlib.Path(folder)
            for name in missing_templates(directory, []):
                (directory / f"{name}.shortcut").write_bytes(b"AEA1fixture")
            self.assertEqual(missing_templates(directory, []), [])
            (directory / "ReelDim-A-Notification.shortcut").write_bytes(b"bplist00")
            self.assertEqual(missing_templates(directory, []), ["ReelDim-A-Notification"])

    def test_signed_template_from_an_older_graph_blocks_the_candidate(self):
        with tempfile.TemporaryDirectory() as folder:
            unsigned = pathlib.Path(folder)
            names = ["ReelDim-A-Apps", "ReelDim-B-Notifications", "ReelDim-C-Banner", "Target-test.app-Notification"]
            for name in names:
                (unsigned / f"{name}.unsigned.shortcut").write_bytes(name.encode())
            manifest = {name: hashlib.sha256(name.encode()).hexdigest() for name in names}
            self.assertEqual(stale_templates(unsigned, manifest, [{"bundleId": "test.app"}]), [])
            (unsigned / "Target-test.app-Notification.unsigned.shortcut").write_bytes(b"newer graph")
            self.assertEqual(stale_templates(unsigned, manifest, [{"bundleId": "test.app"}]),
                             ["Target-test.app-Notification"])

    def test_unified_launcher_templates_missing_unsigned_and_stale_are_caught(self):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            apps = [{"bundleId": "test.app"}]
            self.assertEqual(missing_launcher_templates(root, apps), ["Launcher-test.app"])
            (root / "Launcher-test.app.shortcut").write_bytes(b"bplist00")
            self.assertEqual(missing_launcher_templates(root, apps), ["Launcher-test.app"])
            (root / "Launcher-test.app.shortcut").write_bytes(b"AEA1ok")
            self.assertEqual(missing_launcher_templates(root, apps), [])

            (root / "Launcher-test.app.unsigned.shortcut").write_bytes(b"graph-v1")
            manifest = {"Launcher-test.app": hashlib.sha256(b"graph-v1").hexdigest()}
            self.assertEqual(stale_launcher_templates(root, manifest, apps), [])
            (root / "Launcher-test.app.unsigned.shortcut").write_bytes(b"graph-v2")
            self.assertEqual(stale_launcher_templates(root, manifest, apps), ["Launcher-test.app"])

    def test_home_templates_missing_and_stale_are_caught(self):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            self.assertEqual(missing_home_templates(root), list(HOME_NAMES))
            for name in HOME_NAMES:
                (root / f"{name}.shortcut").write_bytes(b"AEA1ok")
                (root / f"{name}.unsigned.shortcut").write_bytes(name.encode())
            self.assertEqual(missing_home_templates(root), [])
            manifest = {n: hashlib.sha256(n.encode()).hexdigest() for n in HOME_NAMES}
            self.assertEqual(stale_home_templates(root, manifest), [])
            (root / f"{HOME_NAMES[0]}.unsigned.shortcut").write_bytes(b"changed")
            self.assertEqual(stale_home_templates(root, manifest), [HOME_NAMES[0]])
