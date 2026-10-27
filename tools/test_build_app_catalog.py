import json
import os
import tempfile
import unittest

from tools import build_app_catalog as catalog


class ChartParsingTests(unittest.TestCase):
    def test_legacy_rss_keeps_bundle_id_and_genre(self):
        payload = {"feed": {"entry": [{
            "im:name": {"label": "Threads"},
            "id": {"attributes": {"im:bundleId": "com.burbn.barcelona", "im:id": "6446901002"}},
            "category": {"attributes": {"im:id": "6005"}},
        }]}}
        entries = catalog.chart_entries(payload, "social:kr")
        self.assertEqual(entries[0]["bundleId"], "com.burbn.barcelona")
        self.assertEqual(entries[0]["genres"], ["6005"])
        self.assertEqual(entries[0]["source"], "social:kr")

    def test_marketing_feed_without_bundle_id_is_kept_for_filtering(self):
        payload = {"feed": {"results": [{"id": "1", "name": "Tinder", "genres": [{"genreId": "6012"}]}]}}
        entries = catalog.chart_entries(payload, "topfree:us")
        self.assertIsNone(entries[0]["bundleId"])
        self.assertEqual(entries[0]["name"], "Tinder")
        self.assertEqual(entries[0]["genres"], ["6012"])


class CategoryTests(unittest.TestCase):
    def test_dating_wins_over_messaging(self):
        self.assertEqual(catalog.category_for("정오의데이트 소개팅"), "dating")
        self.assertEqual(catalog.category_for("Tinder 틴더"), "dating")

    def test_messaging_and_social(self):
        self.assertEqual(catalog.category_for("KakaoTalk"), "messaging")
        self.assertEqual(catalog.category_for("Instagram"), "social")


class FilterTests(unittest.TestCase):
    def test_only_social_and_dating_lifestyle_are_kept(self):
        entries = [
            {"bundleId": "a", "name": "Instagram", "genres": ["6005"], "source": "social:kr"},
            {"bundleId": "b", "name": "올리브영", "genres": ["6012"], "source": "lifestyle:kr"},
            {"bundleId": "c", "name": "위피", "genres": ["6012"], "source": "lifestyle:kr"},
            {"bundleId": "d", "name": "쇼핑", "genres": ["6024"], "source": "topfree:kr"},
            {"bundleId": "e", "name": "Hinge", "genres": ["6012"], "source": "search:us"},
        ]
        kept = {e["bundleId"] for e in catalog.filter_chart(entries)}
        self.assertEqual(kept, {"a", "c", "e"})


class MergeTests(unittest.TestCase):
    def test_seed_metadata_wins_and_sources_are_merged(self):
        seed = [{"bundleId": "com.x", "name": "X", "category": "social", "verified": True}]
        fetched = [
            {"bundleId": "com.x", "name": "X (chart name)", "genres": ["6005"], "source": "social:kr"},
            {"bundleId": "com.y", "name": "새 소개팅", "genres": ["6012"], "source": "search:kr"},
        ]
        apps = catalog.merge(seed, fetched)
        by_id = {a["bundleId"]: a for a in apps}
        self.assertEqual(by_id["com.x"]["name"], "X")
        self.assertTrue(by_id["com.x"]["verified"])
        self.assertIn("social:kr", by_id["com.x"]["sources"])
        self.assertFalse(by_id["com.y"]["verified"])
        self.assertEqual(by_id["com.y"]["category"], "dating")

    def test_output_is_sorted_by_category_then_name(self):
        seed = [
            {"bundleId": "z", "name": "Zeta", "category": "social", "verified": True},
            {"bundleId": "d", "name": "데이트", "category": "dating", "verified": True},
            {"bundleId": "m", "name": "Messenger", "category": "messaging", "verified": True},
        ]
        apps = catalog.merge(seed, [])
        self.assertEqual([a["category"] for a in apps], ["social", "messaging", "dating"])


class CatalogBuildTests(unittest.TestCase):
    def test_seed_only_build_is_complete_and_deterministic(self):
        seed = catalog.load_seed()
        a = catalog.build_catalog(seed, [], "2026-10-26")
        b = catalog.build_catalog(seed, [], "2026-10-26")
        self.assertEqual(a, b)
        self.assertEqual(len(a["apps"]), len(seed))
        self.assertIn("seed", a["sources"])

    def test_ios_resource_matches_the_committed_catalog(self):
        here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        ios_path = os.path.join(here, "ios", "App", "ReelDim", "Resources", "catalog", "apps.json")
        with open(os.path.join(here, "catalog", "apps.json"), encoding="utf-8") as f:
            expected = json.load(f)
        with open(ios_path, encoding="utf-8") as f:
            actual = json.load(f)
        self.assertEqual(expected, actual)

    def test_korean_names_cover_the_shipped_catalog_and_survive_rebuilds(self):
        with open(catalog.OUT, encoding="utf-8") as f:
            apps = json.load(f)["apps"]
        self.assertTrue(all(a.get("nameKo", "").strip() for a in apps))
        self.assertTrue(all(any("가" <= ch <= "힣" for ch in a["nameKo"]) for a in apps))
        self.assertEqual(apps, catalog.localize_and_sort(apps))
        rebuilt = {a["bundleId"]: a for a in catalog.merge(catalog.load_seed(), [])}
        self.assertEqual(rebuilt["com.burbn.instagram"]["nameKo"], "인스타그램")
        self.assertEqual(rebuilt["com.burbn.barcelona"]["searchAliases"], ["쓰레드"])
        social = [a for a in apps if a["category"] == "social"]
        messaging = [a for a in apps if a["category"] == "messaging"]
        self.assertEqual(social[0]["bundleId"], "com.burbn.instagram")
        self.assertEqual(messaging[0]["bundleId"], "com.iwilab.KakaoTalk")

    def test_check_reports_stale_catalog(self):
        expected = catalog.build_catalog(catalog.load_seed(), [], "2026-10-26")
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "apps.json")
            with open(path, "w", encoding="utf-8") as f:
                json.dump(expected, f)
            self.assertEqual(catalog.check(expected, path), [])
            expected["apps"] = expected["apps"][:-1]
            self.assertTrue(catalog.check(expected, path))


if __name__ == "__main__":
    unittest.main()
