"""Store listing copy: every console field stays inside its limit and complete."""
import copy as copy_module
import glob
import json
import os
import unittest

from tools import store_copy


class StoreCopyTest(unittest.TestCase):
    def setUp(self):
        self.copy, self.shared = store_copy.assemble()

    def test_every_locale_is_complete_and_within_limits(self):
        self.assertEqual([], store_copy.problems(self.copy))
        for tag in store_copy.LOCALES:
            self.assertEqual(store_copy.MANAGED, set(self.copy[tag]), tag)

    def test_ios_copy_does_not_advertise_retired_flow(self):
        # The iOS app has no shared helper, no 3-second banner timer, and no Reels-only preset.
        banned = (
            "helper once", "3-second timer", "Reel-notification preset is retained",
            "three personal automations", "공통 MolReel 동작을 한 번", "3초 타이머",
            "릴스 알림 프리셋도 유지", "drei persönliche Automationen", "tres automatizaciones",
            "trois automatisations", "tre automazioni", "три личные автоматизации",
            "tiga otomatisasi pribadi", "तीन निजी ऑटोमेशन", "ثلاث أتمتات شخصية",
            "ba tự động hóa cá nhân", "ระบบอัตโนมัติส่วนตัวสามรายการ", "üç kişisel otomasyon",
            "3つの個人用オートメーション", "三个个人自动化", "三個個人自動化",
        )
        for tag in store_copy.LOCALES:
            text = self.copy[tag]["iosDescription"]
            for phrase in banned:
                self.assertNotIn(phrase, text, f"{tag}: {phrase}")
        notes = self.shared["reviewNotes"]
        for phrase in ("helper once", "3-second timer", "Reel preset retains",
                       "45-second candidate approximation"):
            self.assertNotIn(phrase, notes)

    def test_checked_in_output_matches_the_authored_sources(self):
        # The committed release file is the one that reaches the consoles.
        expected = json.dumps(self.copy, ensure_ascii=False, indent=2) + "\n"
        with open(store_copy.path("release/store-copy.json"), encoding="utf-8") as handle:
            self.assertEqual(expected, handle.read())

    def test_locales_match_the_shipped_ui_languages(self):
        # en-US and ko had listings before the 15-language UI expansion; each of the
        # other locales must have real iOS UI strings behind it.
        self.assertEqual(17, len(store_copy.LOCALES))
        self.assertEqual({"en-US", "ko"}, set(store_copy.LOCALES) - set(
            os.path.basename(path)[len("ios-"):-len(".json")]
            for path in glob.glob(store_copy.path("i18n/ios-*.json"))
            if not path.endswith(".plural.json")))

    def test_over_long_field_is_rejected(self):
        broken = copy_module.deepcopy(self.copy)
        broken["ja"]["subtitle"] = "あ" * 31
        problems = store_copy.problems(broken)
        self.assertTrue(any("ja.subtitle: 31 chars exceeds 30" in p for p in problems), problems)

    def test_missing_and_empty_fields_are_rejected(self):
        broken = copy_module.deepcopy(self.copy)
        del broken["fr"]["keywords"]
        broken["de"]["promotionalText"] = "   "
        problems = store_copy.problems(broken)
        self.assertIn("fr: missing field keywords", problems)
        self.assertIn("de.promotionalText: empty", problems)

    def test_undisclosed_language_roster_is_rejected(self):
        # The store text promised an English fallback for other languages; the app
        # now ships 17. A description that drops the count would be wrong again.
        broken = copy_module.deepcopy(self.copy)
        broken["es"]["iosDescription"] = broken["es"]["iosDescription"].replace("17", "varias")
        problems = store_copy.problems(broken)
        self.assertIn("es.iosDescription: missing 17", problems)

    def test_android_screenshot_note_must_name_both_platforms(self):
        broken = copy_module.deepcopy(self.copy)
        broken["th"]["androidScreenshotNote"] = "ภาพตัวอย่าง"
        problems = store_copy.problems(broken)
        self.assertIn("th.androidScreenshotNote: missing iOS", problems)
        self.assertIn("th.androidScreenshotNote: missing Android", problems)

    def test_shared_fields_are_required(self):
        original = store_copy.SHARED_KEYS
        try:
            store_copy.SHARED_KEYS = original + ["missingKey"]
            with self.assertRaises(SystemExit):
                store_copy.assemble()
        finally:
            store_copy.SHARED_KEYS = original


if __name__ == "__main__":
    unittest.main()
