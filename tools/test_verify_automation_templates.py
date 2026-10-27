import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from verify_automation_templates import missing_templates


class AutomationResourceTests(unittest.TestCase):
    def test_absent_helper_and_app_templates_block_the_candidate(self):
        with tempfile.TemporaryDirectory() as folder:
            missing = missing_templates(pathlib.Path(folder), [{"bundleId": "test.app"}])
            self.assertIn("MolReel", missing)
            self.assertIn("Target-test.app-Notification", missing)
            self.assertEqual(len(missing), 8)

    def test_unsigned_resource_is_rejected_even_when_the_file_exists(self):
        with tempfile.TemporaryDirectory() as folder:
            directory = pathlib.Path(folder)
            for name in missing_templates(directory, []):
                (directory / f"{name}.shortcut").write_bytes(b"AEA1fixture")
            self.assertEqual(missing_templates(directory, []), [])
            (directory / "MolReel.shortcut").write_bytes(b"bplist00")
            self.assertEqual(missing_templates(directory, []), ["MolReel"])
