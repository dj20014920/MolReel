#!/usr/bin/env python3
"""Build one unified per-app shortcut per catalog app.

Each shortcut bundles two triggers in one file:
1. WFAppInFocusTrigger (opened / closed)
2. WFNotificationTrigger (notifications for that app, no fixed phrase)

All decisions live inside MolReel (`DecideDimIntent` -> 0 nothing, 1 dim, 2 undim):
    If TriggerOutput(WFNotificationTrigger).App has any value:
        DecideDimIntent(event="notify", Title, Subtitle, Body)
    Otherwise If ExtensionInput has any value:
        Get Current App
        If Current App is <the app>:
            ans = DecideDimIntent(event="open")
            If ans >= 2: Turn White Point Off
            Otherwise If ans >= 1: Turn White Point On + 1s recheck
        Otherwise:
            ans = DecideDimIntent(event="close")
            If ans >= 2: Turn White Point Off
    Otherwise (Home-screen icon):
        ans = DecideDimIntent(event="icon")
        If ans >= 1: Turn White Point On
        Open <the app>

Signing sends only publisher-authored static templates to Apple's signing service.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import json
import pathlib
import plistlib
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from generate_shortcuts import ROOT, action, attachment, identifier  # noqa: E402
from generate_target_shortcuts import _base, _descriptor, sign  # noqa: E402
from shortcut_blocks import (  # noqa: E402
    NOTIFY_SEED,
    WHITE_POINT,
    app_condition,
    app_trigger,
    conditional,
    decide_intent,
    dim_block,
    extension_input,
    if_ge,
    notify_trigger,
    trigger_app_attachment,
    trigger_prop_text,
    undim_block,
    white_point,
    wrapped,
)

UNSIGNED = ROOT / "shortcuts/generated/launchers"
BUNDLED = ROOT / "ios/App/ReelDim/Resources/LauncherTemplates"
MANIFEST = ROOT / "shortcuts/generated/signed-launchers.json"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def resource_name(app):
    return f"Launcher-{app['bundleId']}"


def visible_name(app):
    """Default file name; the app may replace it before import."""
    return f"MolReel · {app['name']}"


def build_one(seed, app, notif_seed=None):
    if notif_seed is None:
        notif_seed = plistlib.loads(NOTIFY_SEED.read_bytes())
    bundle_id = app["bundleId"]
    name = resource_name(app)
    uid = lambda key: identifier(name + "." + key)
    descriptor = _descriptor(seed)
    w = _base(seed, name)
    w["WFWorkflowInputContentItemClasses"] = ["WFAppContentItem", "WFStringContentItem"]
    # App trigger first so OPEN/AWAY users only flip the top card; KEYWORD users also flip the second card.
    w["WFWorkflowTriggers"] = [
        app_trigger(uid, app),
        notify_trigger(uid, app, notif_seed),
    ]
    w["WFWorkflowActions"] = [
        conditional(uid, "is-notify", 0, condition=100, left=wrapped(trigger_app_attachment())),
        decide_intent(
            descriptor,
            uid,
            "ask-notify",
            bundle_id,
            "notify",
            notifTitle=trigger_prop_text("Title"),
            notifSubtitle=trigger_prop_text("Subtitle"),
            notifBody=trigger_prop_text("Body"),
        ),
        conditional(uid, "is-notify", 1),
        conditional(uid, "has-input", 0, condition=100, left=wrapped(extension_input())),
        action("is.workflow.actions.getcurrentapp", {"UUID": uid("front")}),
        app_condition(uid, "same", wrapped(attachment(uid("front"), "현재 앱")), app),
        decide_intent(descriptor, uid, "ask-open", bundle_id, "open"),
        if_ge(uid, "open-undim", "ask-open", 2),
        *undim_block(uid, "open-off"),
        conditional(uid, "open-undim", 1),
        if_ge(uid, "open-dim", "ask-open", 1),
        *dim_block(uid, "open", app),
        conditional(uid, "open-dim", 2),
        conditional(uid, "open-undim", 2),
        conditional(uid, "same", 1),
        decide_intent(descriptor, uid, "ask-close", bundle_id, "close"),
        if_ge(uid, "close-undim", "ask-close", 2),
        *undim_block(uid, "close-off"),
        conditional(uid, "close-undim", 2),
        conditional(uid, "same", 2),
        conditional(uid, "has-input", 1),
        decide_intent(descriptor, uid, "ask-icon", bundle_id, "icon"),
        if_ge(uid, "icon-dim", "ask-icon", 1),
        white_point(uid, on=True),
        conditional(uid, "icon-dim", 2),
        action("is.workflow.actions.openapp", {
            "WFAppIdentifier": bundle_id,
            "WFSelectedApp": {"BundleIdentifier": bundle_id, "Name": app["name"]},
            "UUID": uid("open"),
        }),
        conditional(uid, "has-input", 2),
        conditional(uid, "is-notify", 2),
    ]
    return w


def build(seed, apps, notif_seed=None):
    if notif_seed is None:
        notif_seed = plistlib.loads(NOTIFY_SEED.read_bytes())
    return {resource_name(app): build_one(seed, app, notif_seed) for app in apps}


def _sign_one(source, output, workflow, signed_digest):
    staging = output.with_name(output.name + ".signing")
    last_err = None
    for attempt in range(4):
        try:
            sign(source, output, workflow)
            return signed_digest
        except Exception as exc:
            last_err = exc
            staging.unlink(missing_ok=True)
            if attempt < 3:
                time.sleep(1.5 * (attempt + 1))
    raise last_err


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sign", action="store_true")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--app", action="append", help="Limit generation to bundle IDs")
    parser.add_argument("--jobs", type=int, default=2, choices=range(1, 9))
    args = parser.parse_args()
    all_apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
    apps = [app for app in all_apps if not args.app or app["bundleId"] in args.app]
    seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
    notif_seed = plistlib.loads(NOTIFY_SEED.read_bytes())
    UNSIGNED.mkdir(parents=True, exist_ok=True)
    BUNDLED.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST.read_text()) if MANIFEST.exists() and not args.force else {}
    pending = []
    for name, workflow in build(seed, apps, notif_seed).items():
        path = UNSIGNED / f"{name}.unsigned.shortcut"
        data = plistlib.dumps(workflow, sort_keys=True)
        path.write_bytes(data)
        output = BUNDLED / f"{name}.shortcut"
        signed_digest = digest(data)
        rebuild = args.force or manifest.get(name) != signed_digest
        if args.sign and rebuild and output.exists():
            output.unlink()
        if args.sign and (rebuild or not output.exists()):
            pending.append((name, signed_digest, path, output, workflow))
    if args.sign and pending:
        print(f"Signing {len(pending)}/{len(apps)} unified shortcuts with jobs={args.jobs}...", flush=True)
        failed = []
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            futures = {
                pool.submit(_sign_one, source, output, workflow, d): name
                for name, d, source, output, workflow in pending
            }
            for i, fut in enumerate(as_completed(futures), 1):
                name = futures[fut]
                try:
                    manifest[name] = fut.result()
                except Exception as error:
                    failed.append(f"{name}: {error}")
                    continue
                if i % 10 == 0 or i == len(pending):
                    MANIFEST.write_text(json.dumps(manifest, indent=1, sort_keys=True) + "\n")
                    print(f"Signed {i}/{len(pending)} ({name})", flush=True)
        MANIFEST.write_text(json.dumps(manifest, indent=1, sort_keys=True) + "\n")
        if failed:
            raise SystemExit("Signing failed, rerun to retry:\n" + "\n".join(failed))
    if args.sign and not args.app:
        expected = {f"{resource_name(app)}.shortcut" for app in all_apps}
        for stale in BUNDLED.glob("Launcher-*"):
            if stale.name not in expected:
                stale.unlink()


if __name__ == "__main__":
    main()
