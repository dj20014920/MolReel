#!/usr/bin/env python3
"""Build complete app-bound automations using the device-verified native workflow format.

Each target shortcut is self-contained: it carries its app trigger, the validated brightness
write/read-back/acknowledge sequence, the notification wait/restore sequence, and the connection
check. There is no shared helper shortcut to import or run first.

The app binding deliberately omits TeamIdentifier: iOS resolves the bundle ID on import.
Signing sends only publisher-authored static templates to Apple's signing service.
"""
import argparse
import copy
import json
import pathlib
import plistlib
import subprocess
from concurrent.futures import ThreadPoolExecutor

from generate_shortcuts import ROOT, action, attachment, identifier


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
        for event, suffix, state in [("entry", "Entry", "opened"), ("exit", "Exit", "closed"), ("notification", "Notification", None)]:
            name = f"Target-{app_id}-{suffix}"
            uid = lambda key: identifier(name + "." + key)
            w = base(name)
            selected = {"BundleIdentifier": app_id, "Name": app["name"]}
            if state:
                trigger = {"WFTriggerIdentifier": "WFAppInFocusTrigger", "WFTriggerUUID": uid("trigger"),
                           "WFTriggerSerializedParameters": {"WFAppState": state, "WFSelectedApps": selected}}
            else:
                trigger = copy.deepcopy(notification)
                trigger["WFTriggerUUID"] = uid("trigger")
                trigger["WFTriggerSerializedParameters"]["SelectedApps"] = selected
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

            def reading(key):
                node = uid(key)
                nodes.append(action("is.workflow.actions.getdevicedetails",
                                    {"WFDeviceDetail": "Current Brightness", "UUID": node}))
                return attachment(node, "현재 밝기")

            def guarded_write(token_text, prefix, depth=1):
                """The seed's verified shape: validate → write → read → acknowledge, max two writes."""
                validate_id = uid(f"{prefix}-validate-{depth}")
                nodes.append(intent("ValidateOperationIntent", validate_id, token=token_text))
                allowed = attachment(validate_id, "밝기")
                nodes.append(conditional(f"{prefix}-allowed-{depth}", allowed, numeric=True))
                nodes.append(action("is.workflow.actions.setbrightness", {"WFBrightness": allowed}))
                nodes.append(action("is.workflow.actions.delay"))
                observed = reading(f"{prefix}-readback-{depth}")
                ack_id = uid(f"{prefix}-ack-{depth}")
                nodes.append(intent("AcknowledgeOperationIntent", ack_id, token=token_text,
                                    observedBrightness=observed, brightnessUnit="fraction",
                                    validatedBrightness=allowed))
                ack_ref = attachment(ack_id, "밝기 바꾼 결과 알려주기")
                if depth == 1:
                    nodes.append(conditional(f"{prefix}-next", ack_ref))
                    guarded_write(text(ack_ref), prefix, 2)
                    nodes.append(conditional(f"{prefix}-next", end=True))
                nodes.append(conditional(f"{prefix}-allowed-{depth}", end=True))
                return ack_ref

            initial = reading("initial")
            nodes.append(intent("HandleConfiguredAppIntent", uid("begin"), appId=app_id, event=event,
                                currentBrightness=initial))
            operation = attachment(uid("begin"), "작업")
            nodes.append(conditional("operation-token", operation))
            guarded_write(text(operation), "apply")
            if event == "notification":
                window = text(attachment(uid("begin"), "알림 작업"))
                nodes.append(intent("WaitForNotificationWindowIntent", uid("wait"), token=window))
                final = reading("final")
                nodes.append(intent("EndNotificationWindowIntent", uid("end"), token=window,
                                    currentBrightness=final, brightnessUnit="fraction"))
                restore = attachment(uid("end"), "되돌리기")
                nodes.append(conditional("restore-token", restore))
                guarded_write(text(restore), "restore")
                nodes.append(conditional("restore-token", end=True))
            nodes.append(intent("CompleteAutomationConnectionIntent", uid("connection-complete"),
                                token=text(attachment(uid("begin"), "연결 번호"))))
            nodes.append(conditional("operation-token", end=True))
            w["WFWorkflowActions"] = nodes
            workflows[name] = w
    return workflows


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
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        pending = []
        for name, workflow in build(seed, apps).items():
            path = unsigned / f"{name}.unsigned.shortcut"
            data = plistlib.dumps(workflow, sort_keys=True)
            changed = not path.exists() or path.read_bytes() != data
            path.write_bytes(data)
            output = bundled / f"{name}.shortcut"
            rebuild = args.force or changed
            if args.sign and rebuild and output.exists():
                output.unlink()  # A failed regeneration must never leave an older signed graph in the candidate.
            if args.sign and (rebuild or not output.exists()):
                pending.append((name, pool.submit(subprocess.run,
                    ["shortcuts", "sign", "--mode", "anyone", "--input", str(path), "--output", str(output)], check=True)))
        for name, result in pending:
            result.result()
            print(name, flush=True)


if __name__ == "__main__":
    main()
