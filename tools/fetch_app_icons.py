#!/usr/bin/env python3
"""Fetch App Store artwork URLs for the apps in catalog/apps.json.

The iOS UI cannot enumerate installed apps and the catalog has no icon field, so the
icon URL map is kept as a separate resource. URLs are public App Store artwork; the
app shows a local monogram when an image cannot be loaded.

Usage:
  python3 tools/fetch_app_icons.py
  python3 tools/fetch_app_icons.py --check
"""
from __future__ import annotations

import argparse
import concurrent.futures
import datetime as dt
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "catalog", "apps.json")
OUT = os.path.join(ROOT, "catalog", "app_icons.json")
IOS_OUT = os.path.join(ROOT, "ios", "App", "ReelDim", "Resources", "catalog", "app_icons.json")
COUNTRIES = ("kr", "us")
ARTWORK_SIZE = "200x200bb"


def icon_url(bundle_id: str, country: str) -> str | None:
    query = urllib.parse.urlencode({"bundleId": bundle_id, "country": country})
    request = urllib.request.Request(
        f"https://itunes.apple.com/lookup?{query}",
        headers={"User-Agent": "MolReel-catalog/1.0"},
    )
    try:
        with urllib.request.urlopen(request, timeout=25) as response:
            payload = json.loads(response.read().decode("utf-8"))
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, OSError):
        return None
    results = payload.get("results") or []
    if not results:
        return None
    url = results[0].get("artworkUrl100")
    if not url:
        return None
    return url.replace("/100x100bb.", f"/{ARTWORK_SIZE}.")


def fetch_one(bundle_id: str) -> tuple[str, str | None]:
    for country in COUNTRIES:
        url = icon_url(bundle_id, country)
        if url:
            return bundle_id, url
    return bundle_id, None


def build_icons(bundle_ids: list[str], generated_at: str) -> dict:
    icons: dict[str, str] = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        for bundle_id, url in pool.map(fetch_one, bundle_ids):
            if url:
                icons[bundle_id] = url
            else:
                print(f"warning: no artwork for {bundle_id}", file=sys.stderr)
    return {
        "schemaVersion": 1,
        "generatedAt": generated_at,
        "source": "App Store lookup API (kr, then us)",
        "icons": dict(sorted(icons.items())),
    }


def load_bundle_ids(path: str = CATALOG) -> list[str]:
    with open(path, encoding="utf-8") as handle:
        apps = json.load(handle)["apps"]
    return [app["bundleId"] for app in apps]


def check(path: str = OUT, ios_path: str = IOS_OUT) -> list[str]:
    if not os.path.exists(path):
        return ["icon map is missing"]
    with open(path, encoding="utf-8") as handle:
        current = json.load(handle)
    icons = current.get("icons")
    if not isinstance(icons, dict):
        return ["icon map has no icons object"]
    problems = []
    for bundle_id in load_bundle_ids():
        url = icons.get(bundle_id)
        if not url:
            problems.append(f"missing icon {bundle_id}")
        elif not url.startswith("https://"):
            problems.append(f"invalid icon URL {bundle_id}")
    if not os.path.exists(ios_path):
        problems.append("iOS icon resource is missing")
    else:
        with open(ios_path, encoding="utf-8") as handle:
            if json.load(handle) != current:
                problems.append("iOS icon resource differs from catalog/app_icons.json")
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="validate the committed icon map")
    parser.add_argument("--out", default=OUT)
    args = parser.parse_args(argv)

    if args.check:
        problems = check(args.out)
        if problems:
            print("ICON MAP STALE")
            for problem in problems[:40]:
                print(f"  {problem}")
            return 1
        print("ICON MAP OK")
        return 0

    payload = build_icons(load_bundle_ids(), dt.date.today().isoformat())
    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as handle:
        json.dump(payload, handle, ensure_ascii=False, indent=2)
        handle.write("\n")
    if args.out == OUT:
        os.makedirs(os.path.dirname(IOS_OUT), exist_ok=True)
        with open(IOS_OUT, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
    print(f"wrote {args.out}: {len(payload['icons'])} icons")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
