#!/usr/bin/env python3
"""Fail a candidate build if any selectable automation lacks a signed resource."""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]


def missing_templates(directory, apps):
    names = ["MolReel", "ReelDim-A-Notification", "ReelDim-A-Notification-English",
             "ReelDim-B-Entry", "ReelDim-C-Restore"]
    names += [f"Target-{app['bundleId']}-{event}" for app in apps
              for event in ("Entry", "Exit", "Notification")]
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


if __name__ == "__main__":
    apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
    missing = missing_templates(ROOT / "ios/App/ReelDim/Resources/AutomationTemplates", apps)
    if missing:
        print("error: Missing or unsigned automation templates: " + ", ".join(missing), file=sys.stderr)
        print("Run tools/generate_shortcuts.py --sign and tools/generate_target_shortcuts.py --sign.", file=sys.stderr)
        sys.exit(1)
    print(f"Verified {5 + 3 * len(apps)} signed automation resources.")
