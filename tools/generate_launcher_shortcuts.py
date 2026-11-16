#!/usr/bin/env python3
"""Build one home-screen launcher shortcut per catalog app.

Each shortcut has one app trigger (open or close). The trigger supplies the shortcut input; a
home-screen icon supplies none. Just before turning the filter on, the shortcut asks MolReel once
(DimSwitchIntent: 1 = dim, 0 = leave it), which is how the widget and in-app switches take effect.
Turning it off never asks, and nothing here reads brightness.

    If Shortcut Input has any value
        Get Current App
        If Current App is <the app>       # fixed app picker, not a variable
            Ask MolReel
            If answer >= 1
                Turn White Point On
                Wait, Get Current App
                If Current App is <the app>   # still here: turn on again
                    Turn White Point On
        Otherwise
            Turn White Point Off
    Otherwise
        Ask MolReel
        If answer >= 1
            Turn White Point On
        Open <the app>                    # always opens

Switching straight from one dimmed app to another runs the old app's "closed" turn-off and the new
app's "opened" turn-on at the same moment, in either order (iPhone 12 Pro, 2026-11-15: the turn-off
won 6 of 8 switches). The second turn-on lands after both and settles the screen dim.

The signed file's internal name is stable (`Launcher-<bundleId>`). The MolReel app copies it to a
user-visible file name; iOS takes the imported shortcut name and the home-screen default name from
that file name. No customer file is written outside the app's cache.

Signing sends only publisher-authored static templates to Apple's signing service.
"""
import argparse
import copy
import hashlib
import json
import pathlib
import plistlib
import sys
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from generate_shortcuts import ROOT, action, attachment, identifier  # noqa: E402
from generate_target_shortcuts import _base, _descriptor, sign  # noqa: E402

WHITE_POINT = "com.apple.AccessibilityUtilities.AXSettingsShortcuts.AXToggleWhitePointIntent"
UNSIGNED = ROOT / "shortcuts/generated/launchers"
BUNDLED = ROOT / "ios/App/ReelDim/Resources/LauncherTemplates"
MANIFEST = ROOT / "shortcuts/generated/signed-launchers.json"
RECHECK_SECONDS = 1  # whole seconds only: the editor shows 0.7 as "0"; both racing runs end within 0.6 s


def digest(data):
    return hashlib.sha256(data).hexdigest()


def resource_name(app):
    return f"Launcher-{app['bundleId']}"


def visible_name(app):
    """Default file name; the app may replace it before import."""
    return f"MolReel · {app['name']}"


def _wrapped(value):
    return {"Type": "Variable", "Variable": value}


def _conditional(uid, group, mode, *, condition=None, left=None):
    params = {"GroupingIdentifier": uid(group), "WFControlFlowMode": mode}
    if mode == 0:
        params["WFCondition"] = condition
        params["WFInput"] = left
    return action("is.workflow.actions.conditional", params)


def _app_condition(uid, group, left, app):  # app: catalog entry
    """Modern If condition table with an app-object comparison.

    Shortcuts renders the app picker from a predicate row, not from a top-level
    WFConditionalActionString. The row's WFApp holds the fixed app object; on device
    WFSelectedApp (with or without Name) renders as an empty picker.
    """
    return action("is.workflow.actions.conditional", {
        "GroupingIdentifier": uid(group),
        "WFControlFlowMode": 0,
        "WFConditions": {
            "Value": {
                "WFActionParameterFilterPrefix": 0,
                "WFContentPredicateBoundedDate": False,
                "WFActionParameterFilterTemplates": [{
                    "WFCondition": 4,
                    "WFInput": left,
                    "WFApp": {"BundleIdentifier": app["bundleId"], "Name": app["name"]},
                }],
            },
            "WFSerializationType": "WFContentPredicateTableTemplate",
        },
    })


def _white_point(uid, on):
    return action(WHITE_POINT, {"operation": "turn"} if on else {"state": 0, "UUID": uid("off")})


def _ask(descriptor, uid, key, app):
    return action("app.reeldim.ios.DimSwitchIntent", {
        "AppIntentDescriptor": {**descriptor, "AppIntentIdentifier": "DimSwitchIntent"},
        "UUID": uid(key), "appId": app["bundleId"]})


def _if_dim(uid, group, key):
    """Run the branch only when MolReel answered 1."""
    return action("is.workflow.actions.conditional", {
        "GroupingIdentifier": uid(group), "WFControlFlowMode": 0, "WFCondition": 3,
        "WFInput": _wrapped(attachment(uid(key), "화면 어둡게")), "WFNumberValue": "1"})


def build_one(seed, app):
    name = resource_name(app)
    uid = lambda key: identifier(name + "." + key)
    descriptor = _descriptor(seed)
    w = _base(seed, name)
    w["WFWorkflowInputContentItemClasses"] = ["WFAppContentItem", "WFStringContentItem"]
    w["WFWorkflowTriggers"] = [{
        "WFTriggerIdentifier": "WFAppInFocusTrigger",
        "WFTriggerUUID": uid("trigger"),
        "WFTriggerSerializedParameters": {
            "WFAppState": "both",
            "WFSelectedApps": [{"BundleIdentifier": app["bundleId"], "Name": app["name"]}],
        },
    }]
    extension_input = {"Value": {"Type": "ExtensionInput"}, "WFSerializationType": "WFTextTokenAttachment"}
    w["WFWorkflowActions"] = [
        _conditional(uid, "has-input", 0, condition=100, left=_wrapped(extension_input)),
        action("is.workflow.actions.getcurrentapp", {"UUID": uid("front")}),
        _app_condition(uid, "same",
                       _wrapped(attachment(uid("front"), "현재 앱")), app),
        _ask(descriptor, uid, "ask-auto", app),
        _if_dim(uid, "dim-auto", "ask-auto"),
        _white_point(uid, on=True),
        action("is.workflow.actions.delay", {"WFDelayTime": RECHECK_SECONDS, "UUID": uid("wait")}),
        action("is.workflow.actions.getcurrentapp", {"UUID": uid("front-again")}),
        _app_condition(uid, "still",
                       _wrapped(attachment(uid("front-again"), "현재 앱")), app),
        _white_point(uid, on=True),
        _conditional(uid, "still", 2),
        _conditional(uid, "dim-auto", 2),
        _conditional(uid, "same", 1),
        _white_point(uid, on=False),
        _conditional(uid, "same", 2),
        _conditional(uid, "has-input", 1),
        _ask(descriptor, uid, "ask-icon", app),
        _if_dim(uid, "dim-icon", "ask-icon"),
        _white_point(uid, on=True),
        _conditional(uid, "dim-icon", 2),
        action("is.workflow.actions.openapp", {
            "WFAppIdentifier": app["bundleId"],
            "WFSelectedApp": {"BundleIdentifier": app["bundleId"], "Name": app["name"]},
            "UUID": uid("open"),
        }),
        _conditional(uid, "has-input", 2),
    ]
    return w


def build(seed, apps):
    return {resource_name(app): build_one(seed, app) for app in apps}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sign", action="store_true")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--app", action="append", help="Limit generation to bundle IDs")
    parser.add_argument("--jobs", type=int, default=1, choices=range(1, 9))
    args = parser.parse_args()
    all_apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
    apps = [app for app in all_apps if not args.app or app["bundleId"] in args.app]
    seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
    UNSIGNED.mkdir(parents=True, exist_ok=True)
    BUNDLED.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {}
    pending = []
    for name, workflow in build(seed, apps).items():
        path = UNSIGNED / f"{name}.unsigned.shortcut"
        data = plistlib.dumps(workflow, sort_keys=True)
        path.write_bytes(data)
        output = BUNDLED / f"{name}.shortcut"
        rebuild = args.force or manifest.get(name) != digest(data)
        if args.sign and rebuild and output.exists():
            output.unlink()
        if args.sign and (rebuild or not output.exists()):
            pending.append((name, digest(data), path, output, workflow))
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = [(name, d, pool.submit(sign, source, output, workflow))
                   for name, d, source, output, workflow in pending]
        failed = []
        for name, signed_digest, future in futures:
            try:
                future.result()
            except Exception as error:
                failed.append(f"{name}: {error}")
                continue
            manifest[name] = signed_digest
            print(name, flush=True)
    if args.sign:
        MANIFEST.write_text(json.dumps(manifest, indent=1, sort_keys=True) + "\n")
    if failed:
        raise SystemExit("Signing failed, rerun to retry:\n" + "\n".join(failed))
    if args.sign and not args.app:
        expected = {f"{resource_name(app)}.shortcut" for app in all_apps}
        for stale in BUNDLED.glob("Launcher-*.shortcut"):
            if stale.name not in expected:
                stale.unlink()


if __name__ == "__main__":
    main()
