#!/usr/bin/env python3
"""Build the iOS target catalog from the committed seed plus live App Store charts.

Usage:
  python3 tools/build_app_catalog.py --offline     # seed only (deterministic, no network)
  python3 tools/build_app_catalog.py               # seed + KR/US charts
  python3 tools/build_app_catalog.py --check       # compare current file against a rebuild

The catalog is data, not policy: the app may let the user add any bundle id manually.
Charts only supply names/bundle ids; nothing about a user's installed apps is collected.
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import shutil
import sys
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEED = os.path.join(ROOT, "catalog", "apps.seed.json")
OUT = os.path.join(ROOT, "catalog", "apps.json")
IOS_OUT = os.path.join(ROOT, "ios", "App", "ReelDim", "Resources", "catalog", "apps.json")

CATEGORY_ORDER = {"social": 0, "messaging": 1, "dating": 2}
DATING_TERMS = (
    "소개팅", "데이팅", "데이트", "만남", "글램", "위피", "케밋", "정오의데이트", "도트",
    "윌유", "블릿", "라블", "심쿵", "브릿지", "튤립", "아만다", "다이아", "썸데이",
    "tinder", "bumble", "hinge", "dating", "date", "match",
)
MESSAGING_TERMS = (
    "messenger", "telegram", "whatsapp", "line", "kakao", "discord", "band", "wechat",
    "메신저", "카카오톡", "라인", "밴드", "텔레그램", "위챗",
)
SOCIAL_GENRE = "6005"
LIFESTYLE_GENRE = "6012"


def normalized(name: str) -> str:
    return " ".join(name.casefold().split())


def is_dating(name: str) -> bool:
    n = normalized(name)
    return any(term in n for term in DATING_TERMS)


def is_messaging(name: str) -> bool:
    n = normalized(name)
    return any(term in n for term in MESSAGING_TERMS)


def category_for(name: str, default: str = "social") -> str:
    if is_dating(name):
        return "dating"
    if is_messaging(name):
        return "messaging"
    return default


def chart_entries(payload: dict, source: str) -> list[dict]:
    """Normalize both Apple feed shapes into {bundleId?, trackId?, name, genres, source}."""
    feed = payload.get("feed", {})
    out: list[dict] = []
    for entry in feed.get("entry", []):  # legacy RSS, includes bundle ids
        attrs = entry.get("id", {}).get("attributes", {})
        name = entry.get("im:name", {}).get("label")
        bundle = attrs.get("im:bundleId")
        if not name or not bundle:
            continue
        genre = entry.get("category", {}).get("attributes", {}).get("im:id")
        out.append({"bundleId": bundle, "trackId": attrs.get("im:id"), "name": name,
                    "genres": [genre] if genre else [], "source": source})
    for result in feed.get("results", []):  # marketing tools feed, no bundle id
        name = result.get("name")
        bundle = result.get("bundleId")
        genres = [str(g.get("genreId")) for g in result.get("genres", []) if g.get("genreId")]
        if not name:
            continue
        out.append({"bundleId": bundle, "trackId": result.get("id"), "name": name,
                    "genres": genres, "source": source})
    return out


def filter_chart(entries: list[dict]) -> list[dict]:
    """Keep social networking, dating search hits, and lifestyle apps that read as dating."""
    kept = []
    for e in entries:
        genres = set(e.get("genres", []))
        if SOCIAL_GENRE in genres:
            kept.append(e)
        elif LIFESTYLE_GENRE in genres and is_dating(e["name"]):
            kept.append(e)
        elif e["source"].startswith("search:") and (is_dating(e["name"]) or SOCIAL_GENRE in genres):
            kept.append(e)
        elif e["source"].startswith("topfree:") and is_dating(e["name"]):
            kept.append(e)
    return kept


def merge(seed: list[dict], fetched: list[dict]) -> list[dict]:
    """Seed wins name/category/verified; charts add new apps and record provenance."""
    merged: dict[str, dict] = {}
    for app in seed:
        bundle = app["bundleId"]
        merged[bundle] = {
            "bundleId": bundle,
            "name": app["name"],
            "category": app.get("category") or category_for(app["name"]),
            "verified": bool(app.get("verified", False)),
            "sources": ["seed"],
        }
    for app in fetched:
        bundle = app.get("bundleId")
        if not bundle:
            continue
        if bundle in merged:
            if app["source"] not in merged[bundle]["sources"]:
                merged[bundle]["sources"].append(app["source"])
            continue
        merged[bundle] = {
            "bundleId": bundle,
            "name": app["name"],
            "category": category_for(app["name"]),
            "verified": False,
            "sources": [app["source"]],
        }
    return localize_and_sort(list(merged.values()))


def localize_and_sort(apps: list[dict]) -> list[dict]:
    with open(os.path.join(ROOT, "catalog", "app_names.ko.json"), encoding="utf-8") as f:
        korean = json.load(f)["apps"]
    for app in apps:
        if entry := korean.get(app["bundleId"]):
            app["nameKo"] = entry["name"]
            app["searchAliases"] = entry.get("aliases", [])
            if "displayPriority" in entry:
                app["displayPriority"] = entry["displayPriority"]
    return sorted(apps, key=lambda a: (CATEGORY_ORDER.get(a["category"], 9),
                                      a.get("displayPriority", 10000), normalized(a["name"])))


def build_catalog(seed: list[dict], fetched: list[dict], generated_at: str) -> dict:
    apps = merge(seed, filter_chart(fetched))
    sources = sorted({s for a in apps for s in a["sources"]})
    return {
        "schemaVersion": 1,
        "generatedAt": generated_at,
        "sources": sources,
        "apps": apps,
    }


def load_seed(path: str = SEED) -> list[dict]:
    with open(path, encoding="utf-8") as f:
        return json.load(f)["apps"]


def _get_json(url: str) -> dict:
    request = urllib.request.Request(url, headers={"User-Agent": "MolReel-catalog/1.0"})
    with urllib.request.urlopen(request, timeout=25) as response:
        return json.loads(response.read().decode("utf-8"))


def fetch_country(country: str) -> list[dict]:
    base = f"https://itunes.apple.com/{country}/rss/topfreeapplications/limit=100"
    urls = [
        (f"{base}/json", f"topfree:{country}"),
        (f"{base}/genre={SOCIAL_GENRE}/json", f"social:{country}"),
        (f"{base}/genre={LIFESTYLE_GENRE}/json", f"lifestyle:{country}"),
        (f"https://itunes.apple.com/search?{urllib.parse.urlencode({'term': '소개팅' if country == 'kr' else 'dating', 'country': country, 'entity': 'software', 'limit': 50})}",
         f"search:{country}"),
    ]
    entries: list[dict] = []
    for url, source in urls:
        try:
            entries += chart_entries(_get_json(url), source)
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, OSError) as error:
            print(f"warning: {source} unavailable ({error})", file=sys.stderr)
    return entries


def key_of(app: dict) -> tuple:
    return (app["bundleId"], app["name"], app["category"], app["verified"],
            app.get("nameKo"), tuple(app.get("searchAliases", [])), app.get("displayPriority"))


def check(expected: dict, actual_path: str = OUT) -> list[str]:
    if not os.path.exists(actual_path):
        return ["catalog is missing"]
    with open(actual_path, encoding="utf-8") as f:
        current = json.load(f)
    want = {a["bundleId"]: key_of(a) for a in expected["apps"]}
    have = {a["bundleId"]: key_of(a) for a in current.get("apps", [])}
    problems = []
    for bundle in sorted(want.keys() - have.keys()):
        problems.append(f"missing {bundle}")
    for bundle in sorted(have.keys() - want.keys()):
        problems.append(f"unexpected {bundle}")
    for bundle in sorted(want.keys() & have.keys()):
        if want[bundle] != have[bundle]:
            problems.append(f"changed {bundle}: {have[bundle]} -> {want[bundle]}")
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--offline", action="store_true", help="use the committed seed only")
    parser.add_argument("--check", action="store_true", help="fail when catalog/apps.json is stale")
    parser.add_argument("--country", default="kr,us")
    parser.add_argument("--out", default=OUT)
    args = parser.parse_args(argv)

    seed = load_seed()
    fetched: list[dict] = []
    if not args.offline:
        for country in [c.strip() for c in args.country.split(",") if c.strip()]:
            fetched += fetch_country(country)
    stamp = dt.date.today().isoformat()
    catalog = build_catalog(seed, fetched, stamp)

    if args.check:
        problems = check(catalog, args.out)
        if args.out == OUT:
            problems += [f"iOS resource: {p}" for p in check(catalog, IOS_OUT)]
        if problems:
            print("CATALOG STALE")
            for p in problems[:40]:
                print(f"  {p}")
            return 1
        print("CATALOG OK")
        return 0

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(catalog, f, ensure_ascii=False, indent=2)
        f.write("\n")
    if args.out == OUT:
        os.makedirs(os.path.dirname(IOS_OUT), exist_ok=True)
        shutil.copyfile(args.out, IOS_OUT)
    print(f"wrote {args.out}: {len(catalog['apps'])} apps ({len(seed)} seeded)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
