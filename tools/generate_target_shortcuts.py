#!/usr/bin/env python3
"""Build complete app-bound automations using the device-verified native workflow format.

Each target shortcut is self-contained: it carries its app trigger, the validated brightness
write/acknowledge sequence (MolReel reads the screen itself), and the connection check. There is no shared helper shortcut
to import or run first.

The banner shortcut never waits. iOS runs one copy of an automation at a time, so a shortcut that waited
for the banner to go would hold the next banner in a queue and the screen would brighten in between.
Its trigger also covers MolReel's own quiet notification, which the app schedules for the newest
banner's deadline; that run of the same shortcut restores. The user adds one shortcut.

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


def build(seed, apps):
    descriptor = next(a["WFWorkflowActionParameters"]["AppIntentDescriptor"]
                      for a in seed["WFWorkflowActions"]
                      if "AppIntentDescriptor" in a["WFWorkflowActionParameters"])
    notification = plistlib.loads((ROOT / "shortcuts/seeds/instagram-notification.wflow").read_bytes())
    notification = next(t for t in notification["WFWorkflowTriggers"] if t["WFTriggerIdentifier"] == "WFNotificationTrigger")

    def base(name):
        keys = ["WFWorkflowClientVersion", "WFWorkflowMinimumClientVersion", "WFWorkflowMinimumClientVersionString", "WFWorkflowIcon"]
        return {**{k: copy.deepcopy(seed[k]) for k in keys}, "WFWorkflowName": name,
                "WFWorkflowTypes": ["WFWorkflowTypeShowInSearch"], "WFQuickActionSurfaces": [],
                "WFWorkflowImportQuestions": [], "WFWorkflowInputContentItemClasses": ["WFStringContentItem"],
                "WFWorkflowOutputContentItemClasses": ["WFStringContentItem"],
                "WFWorkflowHasShortcutInputVariables": True, "WFWorkflowHasOutputFallback": False}

    def intent(kind, uid, **parameters):
        return action("app.reeldim.ios." + kind, {"AppIntentDescriptor": {
            **descriptor, "AppIntentIdentifier": kind}, "UUID": uid, **parameters})

    workflows = {}
    for app in apps:
        app_id = app["bundleId"]
        # One automation per app for opening and leaving: its trigger input is that app either way, so the graph
        # passes "Get Current App" along and MolReel compares (iPhone 16 Pro, iOS 27, 2026-10-29).
        for event, suffix, state in [("app", "App", "both"), ("notification", "Notification", None)]:
            name = f"Target-{app_id}-{suffix}"
            uid = lambda key: identifier(name + "." + key)
            w = base(name)
            if state:
                w["WFWorkflowInputContentItemClasses"] = ["WFAppContentItem", "WFStringContentItem"]
            selected = {"BundleIdentifier": app_id, "Name": app["name"]}
            if state:
                trigger = {"WFTriggerIdentifier": "WFAppInFocusTrigger", "WFTriggerUUID": uid("trigger"),
                           "WFTriggerSerializedParameters": {"WFAppState": state, "WFSelectedApps": selected}}
            else:
                trigger = copy.deepcopy(notification)
                trigger["WFTriggerUUID"] = uid("trigger")
                # The app's banners dim; MolReel's own end-of-banner notification restores.
                trigger["WFTriggerSerializedParameters"]["SelectedApps"] = [selected, MOLREEL]
                # Any notification from the chosen app; retain the native empty predicate serializer.
                trigger["WFTriggerSerializedParameters"].pop("Conditions", None)
            w["WFWorkflowTriggers"] = [trigger]

            nodes = []
            def conditional(group, value=None, numeric=False, end=False):
                params = {"GroupingIdentifier": uid(group), "WFControlFlowMode": 2 if end else 0}
                if not end:
                    params.update(WFCondition=3 if numeric else 100,
                                  WFInput={"Type": "Variable", "Variable": value})
                    if numeric:
                        params["WFNumberValue"] = "0"
                return action("is.workflow.actions.conditional", params)

            def guarded_write(token_text, prefix, depth=1):
                """validate → write → acknowledge, max two writes. The acknowledgement records the written level:
                MolReel's own reading is stale in the background (iPhone 12 Pro, 2026-10-30), so there is no
                read-back to wait for, and a wait would hold the next banner's run of this shortcut."""
                validate_id = uid(f"{prefix}-validate-{depth}")
                nodes.append(intent("ValidateOperationIntent", validate_id, token=token_text))
                allowed = attachment(validate_id, "밝기")
                nodes.append(conditional(f"{prefix}-allowed-{depth}", allowed, numeric=True))
                nodes.append(action("is.workflow.actions.setbrightness", {"WFBrightness": allowed}))
                ack_id = uid(f"{prefix}-ack-{depth}")
                nodes.append(intent("AcknowledgeOperationIntent", ack_id, token=token_text,
                                    validatedBrightness=allowed))
                ack_ref = attachment(ack_id, "밝기 바꾼 결과 알려주기")
                if depth == 1:
                    nodes.append(conditional(f"{prefix}-next", ack_ref))
                    guarded_write(text(ack_ref), prefix, 2)
                    nodes.append(conditional(f"{prefix}-next", end=True))
                nodes.append(conditional(f"{prefix}-allowed-{depth}", end=True))
                return ack_ref

            # The one brightness read per run. MolReel's own UIScreen read is stale after it slept through a change
            # (Control Center while suspended, iPhone 16 Pro 2026-10-29); the read-back after the write stays in the
            # app because it is awake for that write. One read per run also halves Shortcuts' rate limiter count.
            if not state:
                # The banner time counts from here: MolReel can start 1.1 s later (iPhone 12 Pro, 2026-10-30).
                nodes.append(action("is.workflow.actions.date",
                                    {"WFDateActionMode": "Current Date", "UUID": uid("started")}))
            nodes.append(action("is.workflow.actions.getdevicedetails",
                                {"WFDeviceDetail": "Current Brightness", "UUID": uid("initial")}))
            begin = {"appId": app_id, "event": event, "currentBrightness": attachment(uid("initial"), "현재 밝기")}
            if not state:
                # A Date parameter is a text field in Shortcuts; a bare attachment does not bind to it.
                begin["startedAt"] = text(attachment(uid("started"), "날짜"))
            if state:
                nodes.append(action("is.workflow.actions.getcurrentapp", {"UUID": uid("front")}))
                begin["frontApp"] = text(attachment(uid("front"), "현재 앱"))
                begin["triggerApp"] = {"WFSerializationType": "WFTextTokenString", "Value": {
                    "string": "\ufffc", "attachmentsByRange": {"{0, 1}": {"Type": "ExtensionInput"}}}}
            nodes.append(intent("HandleConfiguredAppIntent", uid("begin"), **begin))
            operation = attachment(uid("begin"), "작업")
            nodes.append(conditional("operation-token", operation))
            guarded_write(text(operation), "apply")
            nodes.append(intent("CompleteAutomationConnectionIntent", uid("connection-complete"),
                                token=text(attachment(uid("begin"), "연결 번호"))))
            nodes.append(conditional("operation-token", end=True))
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
    apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
    if args.app:
        apps = [app for app in apps if app["bundleId"] in args.app]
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
        for name, workflow in build(seed, apps).items():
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
