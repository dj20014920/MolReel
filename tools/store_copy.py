#!/usr/bin/env python3
"""Assemble and validate the per-locale App Store / Google Play listing copy.

Sources:
    i18n/store-shared.json    -> name, URLs, contactEmail, reviewNotes
    i18n/store-<tag>.json     -> title, subtitle, promotionalText, shortDescription,
                                 keywords, androidScreenshotNote,
                                 iosDescription, androidDescription
Output:
    release/store-copy.json   -> shared fields plus one entry per locale

Run:  python3 tools/store_copy.py check     # validate limits and completeness
      python3 tools/store_copy.py build     # rewrite release/store-copy.json
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Order matters: it is the order the store consoles list the locales in.
LOCALES = [
    "en-US", "ko", "ja", "zh-Hans", "zh-Hant", "es", "pt-BR", "fr", "de", "it",
    "ru", "id", "hi", "ar", "vi", "th", "tr",
]

SHARED_KEYS = ["name", "supportURL", "privacyURL", "contactEmail", "reviewNotes"]

# Character limits taken from App Store Connect and Google Play console fields.
LIMITS = {
    "title": 30,               # Play title
    "subtitle": 30,            # App Store subtitle
    "promotionalText": 170,    # App Store promotional text
    "shortDescription": 80,    # Play short description
    "keywords": 100,           # App Store keywords
    "androidScreenshotNote": 500,
    "iosDescription": 4000,
    "androidDescription": 4000,
}

# Every listing must disclose where the app runs, who made it and how to reach support.
REQUIRED_MARKERS = {
    "iosDescription": ["MolReel", "Instagram", "17", "studio@cdjstudio.xyz"],
    "androidDescription": ["MolReel", "Instagram", "17", "studio@cdjstudio.xyz"],
}

MANAGED = {"title", "subtitle", "promotionalText", "shortDescription", "keywords",
           "androidScreenshotNote", "iosDescription", "androidDescription"}


def path(*parts):
    return os.path.join(ROOT, *parts)


def load(rel):
    with open(path(rel), encoding="utf-8") as handle:
        return json.load(handle)


def locale_path(tag):
    return f"i18n/store-{tag}.json"


def assemble():
    shared = load("i18n/store-shared.json")
    missing_shared = [key for key in SHARED_KEYS if key not in shared]
    if missing_shared:
        raise SystemExit(f"i18n/store-shared.json is missing {missing_shared}")
    copy = {key: shared[key] for key in SHARED_KEYS}
    for tag in LOCALES:
        copy[tag] = load(locale_path(tag))
    return copy, shared


def problems(copy):
    out = []
    for tag in LOCALES:
        entry = copy.get(tag)
        if entry is None:
            out.append(f"{tag}: missing locale entry")
            continue
        keys = set(entry)
        for key in sorted(MANAGED - keys):
            out.append(f"{tag}: missing field {key}")
        for key in sorted(keys - MANAGED):
            out.append(f"{tag}: unexpected field {key}")
        for key, limit in LIMITS.items():
            value = entry.get(key)
            if not isinstance(value, str) or not value.strip():
                out.append(f"{tag}.{key}: empty")
                continue
            if len(value) > limit:
                out.append(f"{tag}.{key}: {len(value)} chars exceeds {limit}")
        for field, markers in REQUIRED_MARKERS.items():
            for marker in markers:
                if marker not in entry.get(field, ""):
                    out.append(f"{tag}.{field}: missing {marker}")
        note = entry.get("androidScreenshotNote", "")
        for marker in ("iOS", "Android"):
            if marker not in note:
                out.append(f"{tag}.androidScreenshotNote: missing {marker}")
    return out


def build(copy):
    destination = path("release/store-copy.json")
    with open(destination, "w", encoding="utf-8") as handle:
        handle.write(json.dumps(copy, ensure_ascii=False, indent=2) + "\n")
    return destination


def main(argv):
    command = argv[1] if len(argv) > 1 else "check"
    copy, _ = assemble()
    if command == "build":
        destination = build(copy)
        found = problems(copy)
        for problem in found:
            print("PROBLEM:", problem)
        print(f"Wrote {os.path.relpath(destination, ROOT)} with {len(LOCALES)} locales.")
        return 1 if found else 0
    if command == "check":
        found = problems(copy)
        for problem in found:
            print("PROBLEM:", problem)
        with open(path("release/store-copy.json"), encoding="utf-8") as handle:
            on_disk = handle.read()
        drifted = json.dumps(copy, ensure_ascii=False, indent=2) + "\n" != on_disk
        if drifted:
            found.append("release/store-copy.json differs from i18n sources; run build")
            print("PROBLEM:", found[-1])
        print(f"checked {len(LOCALES)} locales, {len(found)} problems")
        return 1 if found else 0
    raise SystemExit(f"unknown command: {command}")


if __name__ == "__main__":
    sys.exit(main(sys.argv))
