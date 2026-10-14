#!/usr/bin/env python3
"""Inject iOS String Catalog localizations for the target languages.

Input:  i18n/ios-<tag>.json  ->  { "<english source>": "<localized value>", ... }
        i18n/ios-<tag>.plural.json -> { "<english source>": {"one": "...", "other": "..."} }
Fallback: Android values-<qualifier>/strings.xml for English sources that are
identical and contain no format placeholders (keeps wording consistent).

Run:  python3 tools/apply_ios_i18n.py [--lang ja ...]
"""
import argparse
import glob
import json
import os
import re
import sys
import unicodedata
import xml.etree.ElementTree as ET
from collections import OrderedDict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def path(*p):
    return os.path.join(ROOT, *p)


TARGETS = OrderedDict([
    ("ja", "ja"), ("zh-Hans", "zh-rCN"), ("zh-Hant", "zh-rTW"), ("es", "es"),
    ("pt-BR", "pt-rBR"), ("fr", "fr"), ("de", "de"), ("it", "it"), ("ru", "ru"),
    ("id", "in"), ("hi", "hi"), ("ar", "ar"), ("vi", "vi"), ("th", "th"), ("tr", "tr"),
])

# CLDR plural categories used for the single plural string.
PLURAL_CATEGORIES = {
    "ja": ["other"], "zh-Hans": ["other"], "zh-Hant": ["other"],
    "es": ["one", "other"], "pt-BR": ["one", "other"], "fr": ["one", "other"],
    "de": ["one", "other"], "it": ["one", "other"], "ru": ["one", "few", "many", "other"],
    "id": ["other"], "hi": ["one", "other"], "ar": ["zero", "one", "two", "few", "many", "other"],
    "vi": ["other"], "th": ["other"], "tr": ["one", "other"],
}


def android_map(qualifier):
    base = ET.parse(path("android/app/src/main/res/values/strings.xml")).getroot()
    loc = ET.parse(path("android/app/src/main/res", f"values-{qualifier}", "strings.xml")).getroot()
    en = {}
    for c in base:
        if c.tag == "string":
            en[c.get("name")] = c.text or ""
    tr = {}
    for c in loc:
        if c.tag == "string":
            tr[c.get("name")] = c.text or ""
    out = {}
    for name, english in en.items():
        if name in tr and "%" not in english:
            out[english] = tr[name]
    return out


def ios_english(entry):
    loc = entry.get("localizations", {})
    en = loc.get("en", {})
    if "variations" in en:
        plural = en["variations"].get("plural", {})
        return plural.get("other", {}).get("stringUnit", {}).get("value", "")
    return en.get("stringUnit", {}).get("value", "")


def ios_plural_english(entry):
    loc = entry.get("localizations", {})
    plural = loc.get("en", {}).get("variations", {}).get("plural", {})
    return {q: v.get("stringUnit", {}).get("value", "") for q, v in plural.items()}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lang", action="append")
    args = ap.parse_args()
    tags = args.lang or list(TARGETS)

    catalog_path = path("ios/App/ReelDim/Localizable.xcstrings")
    with open(catalog_path, encoding="utf-8") as f:
        catalog = json.load(f, object_pairs_hook=OrderedDict)
    strings = catalog["strings"]

    report = {}
    for tag in tags:
        json_path = path("i18n", f"ios-{tag}.json")
        with open(json_path, encoding="utf-8") as f:
            authored = json.load(f)
        plural_path = path("i18n", f"ios-{tag}.plural.json")
        authored_plural = {}
        if os.path.isfile(plural_path):
            with open(plural_path, encoding="utf-8") as f:
                authored_plural = json.load(f)
        fallback = android_map(TARGETS[tag])

        missing = []
        for key, entry in strings.items():
            loc = entry.setdefault("localizations", OrderedDict())
            en = loc.get("en", {})
            if "variations" in en:
                english = ios_english(entry)
                forms = authored_plural.get(english)
                if not forms:
                    missing.append(f"PLURAL:{english[:50]}")
                    continue
                plural = OrderedDict()
                for q in PLURAL_CATEGORIES[tag]:
                    if q not in forms:
                        missing.append(f"PLURAL:{english[:30]}:{q}")
                        continue
                    plural[q] = OrderedDict([("stringUnit", OrderedDict([
                        ("state", "translated"), ("value", forms[q])]))])
                loc[tag] = OrderedDict([("variations", OrderedDict([("plural", plural)]))])
                continue
            english = en.get("stringUnit", {}).get("value", "")
            if english == "":
                continue
            if english in authored:
                value = authored[english]
                origin = "authored"
            elif english in fallback:
                value = fallback[english]
                origin = "android"
            else:
                missing.append(english[:60])
                continue
            loc[tag] = OrderedDict([("stringUnit", OrderedDict([
                ("state", "translated"), ("value", value)]))])
        report[tag] = (len(authored), len(missing), missing)

    with open(catalog_path, "w", encoding="utf-8") as f:
        f.write(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n")

    for tag, (n, nm, missing) in report.items():
        print(f"{tag}: authored={n} missing={nm}")
        for m in missing[:15]:
            print("    MISS:", m)
    return 0


if __name__ == "__main__":
    sys.exit(main())
