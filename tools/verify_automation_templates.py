#!/usr/bin/env python3
"""Fail a candidate build if any selectable automation lacks a signed resource, or if a signed resource was
made from an older graph than the generated one (every app must ship the same shortcut)."""
import hashlib
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
EVENTS = ("Notification",)


def missing_templates(directory, apps):
    names = ["ReelDim-A-Notification", "ReelDim-A-Notification-English",
             "ReelDim-B-Entry", "ReelDim-C-Restore", "ReelDim-A-Apps", "ReelDim-B-Notifications", "ReelDim-C-Banner"]
    names += [f"Target-{app['bundleId']}-{event}" for app in apps for event in EVENTS]
    missing = []
    for name in names:
        file = directory / f"{name}.shortcut"
        try:
            with file.open("rb") as resource:
                if resource.read(4) != b"AEA1":
                    missing.append(name)
        except OSError:
            missing.append(name)
    return missing


def stale_templates(unsigned, manifest, apps):
    """Targets whose generated graph differs from the one recorded when its signed file was made."""
    stale = []
    names = ["ReelDim-A-Apps", "ReelDim-B-Notifications", "ReelDim-C-Banner"]
    names += [f"Target-{app['bundleId']}-{event}" for app in apps for event in EVENTS]
    for name in names:
        try:
            current = hashlib.sha256((unsigned / f"{name}.unsigned.shortcut").read_bytes()).hexdigest()
        except OSError:
            current = None
        if current is None or manifest.get(name) != current:
            stale.append(name)
    return stale


if __name__ == "__main__":
    apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
    missing = missing_templates(ROOT / "ios/App/ReelDim/Resources/AutomationTemplates", apps)
    if missing:
        print("error: Missing or unsigned automation templates: " + ", ".join(missing), file=sys.stderr)
        print("Run tools/generate_shortcuts.py --sign and tools/generate_target_shortcuts.py --sign.", file=sys.stderr)
        sys.exit(1)
    manifest_file = ROOT / "shortcuts/generated/signed-targets.json"
    manifest = json.loads(manifest_file.read_text()) if manifest_file.exists() else {}
    stale = stale_templates(ROOT / "shortcuts/generated/targets", manifest, apps)
    if stale:
        print(f"error: {len(stale)} signed app templates are older than the generated graph: "
              + ", ".join(stale[:5]) + (" …" if len(stale) > 5 else ""), file=sys.stderr)
        print("Run tools/generate_target_shortcuts.py --sign.", file=sys.stderr)
        sys.exit(1)
    print(f"Verified {7 + len(EVENTS) * len(apps)} signed automation resources.")
