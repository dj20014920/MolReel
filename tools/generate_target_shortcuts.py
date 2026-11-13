#!/usr/bin/env python3
"""Build complete app-bound automations using the device-verified native workflow format.

Every shortcut has the same short body: read the screen brightness, ask MolReel what to write (a level, -1 = nothing),
write it with Set Brightness, report it, and write once more if MolReel hands back a restore level.
The number test is Shortcuts' "is greater than or equal to" (WFCondition 3), so "nothing to write" is -1, never 0.

    Get Current Brightness → BeginBrightness → If level ≥ 0 → Set Brightness → SettleBrightness
                                                              → If level ≥ 0 → Set Brightness → SettleBrightness

B records its write and returns promptly. The separate C automation wakes early and waits for the latest deadline,
then reads brightness afresh and checks the deadline again before restoring. A scheduled notification is the fallback
if that run dies. Only C's graph has a wait-before-read stage; B is never held by the banner timer.
There is no shared helper shortcut to import or run first. One global app-open/close shortcut covers entry and exit for every
target. New installations use three common A/B/C automations; per-app B templates remain for compatibility.

The app binding deliberately omits TeamIdentifier: iOS resolves the bundle ID on import.
Signing sends only publisher-authored static templates to Apple's signing service.
"""
import argparse
import copy
import hashlib
import json
import pathlib
import plistlib
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor

from generate_shortcuts import ROOT, action, attachment, identifier


MOLREEL = {"BundleIdentifier": "app.reeldim.ios", "Name": "MolReel"}
# Hash of the unsigned graph each signed template came from; verify_automation_templates.py rejects a
# signed file whose graph has since changed, so one app can never be left on an older shortcut.
SIGNED_MANIFEST = ROOT / "shortcuts/generated/signed-targets.json"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def text(value):
    if isinstance(value, str):
        return {"WFSerializationType": "WFTextTokenString", "Value": {"string": value, "attachmentsByRange": {}}}
    return {"WFSerializationType": "WFTextTokenString", "Value": {
        "string": "\ufffc", "attachmentsByRange": {"{0, 1}": value["Value"]}}}


def _descriptor(seed):
    return next(a["WFWorkflowActionParameters"]["AppIntentDescriptor"]
                for a in seed["WFWorkflowActions"] if "AppIntentDescriptor" in a["WFWorkflowActionParameters"])


def _base(seed, name):
    keys = ["WFWorkflowClientVersion", "WFWorkflowMinimumClientVersion", "WFWorkflowMinimumClientVersionString", "WFWorkflowIcon"]
    return {**{k: copy.deepcopy(seed[k]) for k in keys}, "WFWorkflowName": name,
            "WFWorkflowTypes": ["WFWorkflowTypeShowInSearch"], "WFQuickActionSurfaces": [],
            "WFWorkflowImportQuestions": [], "WFWorkflowInputContentItemClasses": ["WFStringContentItem"],
            "WFWorkflowOutputContentItemClasses": ["WFStringContentItem"],
            "WFWorkflowHasShortcutInputVariables": True, "WFWorkflowHasOutputFallback": False}


def _intent(descriptor, kind, uid, **parameters):
    return action("app.reeldim.ios." + kind, {"AppIntentDescriptor": {
        **descriptor, "AppIntentIdentifier": kind}, "UUID": uid, **parameters})


def _conditional(uid, group, value=None, end=False):
    """`If <value> is greater than or equal to 0` (or its End If). MolReel answers -1 for "nothing to write"."""
    params = {"GroupingIdentifier": uid(group), "WFControlFlowMode": 2 if end else 0}
    if not end:
        params.update(WFCondition=3, WFInput={"Type": "Variable", "Variable": value}, WFNumberValue="0")
    return action("is.workflow.actions.conditional", params)


def _write_levels(nodes, descriptor, uid, level):
    """Write `level`, report it, and write once more when the report hands back a restore level.
    The report records the written level (MolReel's own reading is stale in the background, iPhone 12 Pro, 2026-10-30)."""
    nodes.append(_conditional(uid, "write", level))
    nodes.append(action("is.workflow.actions.setbrightness", {"WFBrightness": level}))
    settle = uid("settle")
    nodes.append(_intent(descriptor, "SettleBrightnessIntent", settle, level=level))
    restore = attachment(settle, "다음 밝기")
    nodes.append(_conditional(uid, "restore", restore))
    nodes.append(action("is.workflow.actions.setbrightness", {"WFBrightness": restore}))
    nodes.append(_intent(descriptor, "SettleBrightnessIntent", uid("settle-restore"), level=restore))
    nodes.append(_conditional(uid, "restore", end=True))
    nodes.append(_conditional(uid, "write", end=True))


def _read_brightness(nodes, uid):
    # The one brightness read per run. MolReel's own UIScreen read is stale after it slept through a change
    # (Control Center while suspended, iPhone 16 Pro 2026-10-29), and one read per run keeps Shortcuts' rate limiter
    # (repeated brightness actions are delayed 1, 2, 4 ... s) from counting twice.
    nodes.append(action("is.workflow.actions.getdevicedetails",
                        {"WFDeviceDetail": "Current Brightness", "UUID": uid("initial")}))
    return attachment(uid("initial"), "현재 밝기")


def _notification_trigger(uid, apps):
    seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-notification.wflow").read_bytes())
    trigger = copy.deepcopy(next(t for t in seed["WFWorkflowTriggers"] if t["WFTriggerIdentifier"] == "WFNotificationTrigger"))
    trigger["WFTriggerUUID"] = uid("trigger")
    trigger["WFTriggerSerializedParameters"]["SelectedApps"] = apps
    # Any notification from the chosen app; retain the native empty predicate serializer.
    trigger["WFTriggerSerializedParameters"].pop("Conditions", None)
    return trigger


def build(seed, apps):
    descriptor = _descriptor(seed)
    workflows = {}
    for app in apps:
        app_id = app["bundleId"]
        # Opening and leaving is covered by the one global shortcut; only the app's banners remain.
        name = f"Target-{app_id}-Notification"
        uid = lambda key, name=name: identifier(name + "." + key)
        w = _base(seed, name)
        # The app's banners dim. MolReel's own quiet safety-net notification goes to the global shortcut instead.
        w["WFWorkflowTriggers"] = [_notification_trigger(uid, [{"BundleIdentifier": app_id, "Name": app["name"]}])]
        nodes = []
        brightness = _read_brightness(nodes, uid)
        nodes.append(_intent(descriptor, "BeginBrightnessIntent", uid("begin"), appId=app_id, event="notification",
                             currentBrightness=brightness,
                             # Native export, iPhone 12 Pro: Date needs a text token and the trigger's output.
                             notificationDate=text({"Value": {
                                 "Type": "TriggerOutput", "TriggerIdentifier": "WFNotificationTrigger",
                                 "Aggrandizements": [{"Type": "WFPropertyVariableAggrandizement", "PropertyName": "Date"}],
                             }})))
        _write_levels(nodes, descriptor, uid, attachment(uid("begin"), "밝기"))
        w["WFWorkflowActions"] = nodes
        workflows[name] = w
    return workflows


def build_global(seed, apps, *, notification_preflight=True):
    """Common A/B/C. Experimental no-preflight B still filters inside Begin before any write."""
    descriptor = _descriptor(seed)
    workflows = {}

    name = "ReelDim-A-Apps"
    uid = lambda key, name=name: identifier(name + "." + key)
    w = _base(seed, name)
    w["WFWorkflowInputContentItemClasses"] = ["WFAppContentItem", "WFStringContentItem"]
    w["WFWorkflowTriggers"] = [{
        "WFTriggerIdentifier": "WFAppInFocusTrigger",
        "WFTriggerUUID": uid("trigger"),
        "WFTriggerSerializedParameters": {
            "WFAppState": "both",
            "WFSelectedApps": [{"BundleIdentifier": app["bundleId"], "Name": app["name"]} for app in apps],
        },
    }]
    nodes = []
    brightness = _read_brightness(nodes, uid)
    nodes.append(action("is.workflow.actions.getcurrentapp", {"UUID": uid("front")}))
    nodes.append(_intent(descriptor, "BeginBrightnessIntent", uid("begin"), appId="*", event="app",
                         currentBrightness=brightness,
                         frontApp=text(attachment(uid("front"), "현재 앱")),
                         triggerApp={"WFSerializationType": "WFTextTokenString", "Value": {
                             "string": "\ufffc", "attachmentsByRange": {"{0, 1}": {"Type": "ExtensionInput"}}}}))
    _write_levels(nodes, descriptor, uid, attachment(uid("begin"), "밝기"))
    w["WFWorkflowActions"] = nodes
    workflows[name] = w

    name = "ReelDim-B-Notifications"
    uid = lambda key, name=name: identifier(name + "." + key)
    w = _base(seed, name)
    w["WFWorkflowTriggers"] = [_notification_trigger(uid, [
        {"BundleIdentifier": app["bundleId"], "Name": app["name"]} for app in apps
    ])]
    source_app = text({"Value": {
        "Type": "TriggerOutput", "TriggerIdentifier": "WFNotificationTrigger",
        "Aggrandizements": [{"Type": "WFPropertyVariableAggrandizement", "PropertyName": "App"}],
    }})
    nodes = []
    if notification_preflight:
        nodes.append(_intent(descriptor, "CheckNotificationTargetIntent", uid("check"), triggerApp=source_app))
        nodes.append(_conditional(uid, "selected", attachment(uid("check"), "대상 알림")))
    # No-preflight trades one app round trip for a brightness read even when the source is disabled.
    brightness = _read_brightness(nodes, uid)
    nodes.append(_intent(descriptor, "BeginBrightnessIntent", uid("begin"), appId="*", event="notification",
                         triggerApp=source_app, currentBrightness=brightness,
                         notificationDate=text({"Value": {
                             "Type": "TriggerOutput", "TriggerIdentifier": "WFNotificationTrigger",
                             "Aggrandizements": [{"Type": "WFPropertyVariableAggrandizement", "PropertyName": "Date"}],
                         }})))
    _write_levels(nodes, descriptor, uid, attachment(uid("begin"), "밝기"))
    if notification_preflight:
        nodes.append(_conditional(uid, "selected", end=True))
    w["WFWorkflowActions"] = nodes
    workflows[name] = w

    name = "ReelDim-C-Banner"
    uid = lambda key, name=name: identifier(name + "." + key)
    w = _base(seed, name)
    w["WFWorkflowTriggers"] = [_notification_trigger(uid, [MOLREEL])]
    nodes = [_intent(descriptor, "WaitForBannerRestoreIntent", uid("wait"))]
    nodes.append(_conditional(uid, "ready", attachment(uid("wait"), "복구 시각")))
    # Read after C's wait, not before it: a user change during the wait must never be overwritten.
    brightness = _read_brightness(nodes, uid)
    nodes.append(_intent(descriptor, "EndBannerBrightnessIntent", uid("end"), currentBrightness=brightness))
    _write_levels(nodes, descriptor, uid, attachment(uid("end"), "밝기"))
    nodes.append(_conditional(uid, "ready", end=True))
    w["WFWorkflowActions"] = nodes
    workflows[name] = w

    return workflows


def signed_graph(path):
    """The workflow inside a signed .shortcut (AEA signed with the leaf certificate it carries)."""
    data = path.read_bytes()
    size = int.from_bytes(data[8:12], "little")
    leaf = plistlib.loads(data[12:12 + size])["SigningCertificateChain"][0]
    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)
        key = subprocess.run(["openssl", "x509", "-inform", "der", "-pubkey", "-noout"], input=leaf,
                             capture_output=True, check=True).stdout
        (tmp / "key.pem").write_bytes(key)
        subprocess.run(["aea", "decrypt", "-i", str(path), "-o", str(tmp / "a.aar"), "-sign-pub", str(tmp / "key.pem")],
                       capture_output=True, check=True)
        subprocess.run(["aa", "extract", "-i", str(tmp / "a.aar"), "-d", str(tmp / "x")], capture_output=True, check=True)
        return plistlib.loads((tmp / "x/Shortcut.wflow").read_bytes())


def sign(source, output, workflow):
    # The file `shortcuts sign` writes is purged by macOS minutes later (seen 2026-10-28); keep a copy.
    staging = output.with_name(output.name + ".signing")
    subprocess.run(["shortcuts", "sign", "--mode", "anyone", "--input", str(source), "--output", str(staging)],
                   check=True)
    # Parallel `shortcuts sign` runs can hand back another job's graph (2026-10-29: Instagram Exit came back as
    # TikTok Entry). Never bundle a signed file whose trigger and actions are not the ones asked for.
    signed = signed_graph(staging)
    if any(signed.get(key) != workflow[key] for key in ("WFWorkflowTriggers", "WFWorkflowActions")):
        staging.unlink()
        raise RuntimeError(f"{output.name}: signed graph differs from {source.name}")
    output.write_bytes(staging.read_bytes())
    staging.unlink()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sign", action="store_true")
    parser.add_argument("--force", action="store_true",
                        help="Re-sign every generated target even if the unsigned file is unchanged")
    parser.add_argument("--app", action="append", help="Limit generation to bundle IDs")
    parser.add_argument("--jobs", type=int, default=1, choices=range(1, 9))
    args = parser.parse_args()
    all_apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
    apps = [app for app in all_apps if not args.app or app["bundleId"] in args.app]
    seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
    unsigned = ROOT / "shortcuts/generated/targets"
    bundled = ROOT / "ios/App/ReelDim/Resources/AutomationTemplates"
    unsigned.mkdir(parents=True, exist_ok=True)
    # The old shared helper is no longer part of the user flow.
    for stale in [unsigned / "MolReel.unsigned.shortcut", bundled / "MolReel.shortcut"]:
        if stale.exists():
            stale.unlink()
    manifest = json.loads(SIGNED_MANIFEST.read_text()) if SIGNED_MANIFEST.exists() else {}
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        pending = []
        for name, workflow in {**build(seed, apps), **build_global(seed, all_apps)}.items():
            path = unsigned / f"{name}.unsigned.shortcut"
            data = plistlib.dumps(workflow, sort_keys=True)
            path.write_bytes(data)
            output = bundled / f"{name}.shortcut"
            rebuild = args.force or manifest.get(name) != digest(data)
            if args.sign and rebuild and output.exists():
                output.unlink()  # A failed regeneration must never leave an older signed graph in the candidate.
            if args.sign and (rebuild or not output.exists()):
                pending.append((name, digest(data), pool.submit(sign, path, output, workflow)))
        # Apple's signing service fails now and then; record every file that did sign so a rerun only retries the rest.
        failed = []
        try:
            for name, signed_digest, result in pending:
                try:
                    result.result()
                except Exception as error:
                    failed.append(f"{name}: {error}")
                    continue
                manifest[name] = signed_digest
                print(name, flush=True)
        finally:
            SIGNED_MANIFEST.write_text(json.dumps(manifest, indent=1, sort_keys=True) + "\n")
        if failed:
            raise SystemExit("Signing failed, rerun to retry:\n" + "\n".join(failed))


if __name__ == "__main__":
    main()
