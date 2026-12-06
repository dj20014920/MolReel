#!/usr/bin/env python3
"""Fail a candidate build if any selectable or shipped automation lacks a signed resource,
or if a signed resource was made from an older graph than the generated one."""
import hashlib
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
EVENTS = ("Notification",)
HOME_NAMES = ("Home-Arrive", "Home-Arrive-Silent", "Home-Leave", "Home-Leave-Silent")


def _check_aea1(directory, names):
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


def _check_stale(unsigned, manifest, names):
    stale = []
    for name in names:
        try:
            current = hashlib.sha256((unsigned / f"{name}.unsigned.shortcut").read_bytes()).hexdigest()
        except OSError:
            current = None
        if current is None or manifest.get(name) != current:
            stale.append(name)
    return stale


def missing_templates(directory, apps):
    names = ["ReelDim-A-Notification", "ReelDim-A-Notification-English",
             "ReelDim-B-Entry", "ReelDim-C-Restore", "ReelDim-A-Apps", "ReelDim-B-Notifications", "ReelDim-C-Banner"]
    names += [f"Target-{app['bundleId']}-{event}" for app in apps for event in EVENTS]
    return _check_aea1(directory, names)


def stale_templates(unsigned, manifest, apps):
    """Targets whose generated graph differs from the one recorded when its signed file was made."""
    names = ["ReelDim-A-Apps", "ReelDim-B-Notifications", "ReelDim-C-Banner"]
    names += [f"Target-{app['bundleId']}-{event}" for app in apps for event in EVENTS]
    return _check_stale(unsigned, manifest, names)


def missing_launcher_templates(directory, apps):
    return _check_aea1(directory, [f"Launcher-{app['bundleId']}" for app in apps])


def stale_launcher_templates(unsigned, manifest, apps):
    return _check_stale(unsigned, manifest, [f"Launcher-{app['bundleId']}" for app in apps])


def missing_home_templates(directory):
    return _check_aea1(directory, HOME_NAMES)


def stale_home_templates(unsigned, manifest):
    return _check_stale(unsigned, manifest, HOME_NAMES)


def _fail_if(items, message, hint):
    if not items:
        return
    print(f"error: {message}: " + ", ".join(items[:5]) + (" …" if len(items) > 5 else ""), file=sys.stderr)
    print(hint, file=sys.stderr)
    sys.exit(1)


if __name__ == "__main__":
    apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]

    missing_legacy = missing_templates(ROOT / "ios/App/ReelDim/Resources/AutomationTemplates", apps)
    _fail_if(missing_legacy, "Missing or unsigned legacy automation templates",
             "Run tools/generate_shortcuts.py --sign and tools/generate_target_shortcuts.py --sign.")
    legacy_manifest_file = ROOT / "shortcuts/generated/signed-targets.json"
    legacy_manifest = json.loads(legacy_manifest_file.read_text()) if legacy_manifest_file.exists() else {}
    stale_legacy = stale_templates(ROOT / "shortcuts/generated/targets", legacy_manifest, apps)
    _fail_if(stale_legacy, f"{len(stale_legacy)} signed legacy templates are older than the generated graph",
             "Run tools/generate_target_shortcuts.py --sign.")

    launcher_dir = ROOT / "ios/App/ReelDim/Resources/LauncherTemplates"
    missing_launchers = missing_launcher_templates(launcher_dir, apps)
    _fail_if(missing_launchers, "Missing or unsigned unified launcher templates",
             "Run python3 tools/generate_launcher_shortcuts.py --sign.")
    leftovers = [p.name for p in launcher_dir.glob("*.signing")] if launcher_dir.exists() else []
    _fail_if(leftovers, "Stray .signing files found in LauncherTemplates",
             "Finish signing and clean stray .signing files.")
    launcher_manifest_file = ROOT / "shortcuts/generated/signed-launchers.json"
    launcher_manifest = json.loads(launcher_manifest_file.read_text()) if launcher_manifest_file.exists() else {}
    stale_launchers = stale_launcher_templates(ROOT / "shortcuts/generated/launchers", launcher_manifest, apps)
    _fail_if(stale_launchers, f"{len(stale_launchers)} signed unified launcher templates are older than the generated graph",
             "Run python3 tools/generate_launcher_shortcuts.py --sign.")

    missing_home = missing_home_templates(ROOT / "ios/App/ReelDim/Resources/HomeTemplates")
    _fail_if(missing_home, "Missing or unsigned home templates",
             "Run python3 tools/generate_home_shortcuts.py --sign.")
    home_manifest_file = ROOT / "shortcuts/generated/signed-home.json"
    home_manifest = json.loads(home_manifest_file.read_text()) if home_manifest_file.exists() else {}
    stale_home = stale_home_templates(ROOT / "shortcuts/generated/home", home_manifest)
    _fail_if(stale_home, f"{len(stale_home)} signed home templates are older than the generated graph",
             "Run python3 tools/generate_home_shortcuts.py --sign.")

    print(
        f"Verified {7 + len(EVENTS) * len(apps)} legacy automation, "
        f"{len(apps)} unified launcher, and {len(HOME_NAMES)} home signed templates."
    )
