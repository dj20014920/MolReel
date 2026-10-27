#!/usr/bin/env python3
"""Build complete app-bound automations using the device-verified native workflow format.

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

HELPER = "MolReel"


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

    def run(value, uid, self_reference=False):
        return action("is.workflow.actions.runworkflow", {
            "WFWorkflowName": HELPER, "WFWorkflow": {"isSelf": self_reference, "workflowName": HELPER},
            "WFInput": value, "UUID": uid})

    helper = base(HELPER)
    token = {"Value": {"Type": "Variable", "VariableName": "Operation"}, "WFSerializationType": "WFTextTokenAttachment"}
    uid = lambda key: identifier("shared-helper." + key)
    def conditional(group, value=None, numeric=False, end=False, otherwise=False):
        p = {"GroupingIdentifier": uid(group), "WFControlFlowMode": 1 if otherwise else 2 if end else 0}
        if not end and not otherwise:
            p.update(WFCondition=3 if numeric else 100, WFInput={"Type": "Variable", "Variable": value})
            if numeric: p["WFNumberValue"] = "0"
        return action("is.workflow.actions.conditional", p)

    actions = []
    def reading(key):
        node = uid(key)
        actions.append(action("is.workflow.actions.getdevicedetails", {"WFDeviceDetail": "Current Brightness", "UUID": node}))
        return attachment(node, "현재 밝기")

    def guarded_write(token_text, index):
        """The seed's verified shape: validate → write → read → acknowledge, max two writes."""
        validate_id = uid(f"validate-{index}")
        actions.append(intent("ValidateOperationIntent", validate_id, token=token_text))
        allowed = attachment(validate_id, "밝기")
        actions.append(conditional(f"allowed-{index}", allowed, numeric=True))
        actions.append(action("is.workflow.actions.setbrightness", {"WFBrightness": allowed}))
        actions.append(action("is.workflow.actions.delay"))
        observed = reading(f"readback-{index}")
        ack_id = uid(f"ack-{index}")
        actions.append(intent("AcknowledgeOperationIntent", ack_id, token=token_text,
                              observedBrightness=observed, brightnessUnit="fraction",
                              validatedBrightness=allowed))
        ack_ref = attachment(ack_id, "밝기 바꾼 결과 알려주기")
        if index == 1:
            actions.append(conditional("next", ack_ref))
            guarded_write(text(ack_ref), 2)
            actions.append(conditional("next", end=True))
        actions.append(conditional(f"allowed-{index}", end=True))
        return ack_ref

    actions.append(action("is.workflow.actions.setvariable", {"WFVariableName": "Operation", "WFInput": {
        "Value": {"Type": "ExtensionInput"}, "WFSerializationType": "WFTextTokenAttachment"}}))
    actions.append(conditional("token", token))
    guarded_write(text(token), 1)
    # With no Shortcut Input, prove the data-sharing path without changing brightness or running ourselves.
    actions.append(conditional("token", otherwise=True))
    setup_reading = reading("connect-reading")
    actions.append(intent("PrepareAutomationConnectionIntent", uid("connect"), currentBrightness=setup_reading))
    setup_observed = reading("connect-observed")
    actions.append(intent("AcknowledgeOperationIntent", uid("connect-ack"),
                          token=text(attachment(uid("connect"), "연결 확인")),
                          observedBrightness=setup_observed, brightnessUnit="fraction"))
    actions.append(conditional("token", end=True))
    actions.append(action("is.workflow.actions.output", {"WFOutput": text("")}))
    helper["WFWorkflowActions"] = actions
    workflows = {HELPER: helper}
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
            nodes = [action("is.workflow.actions.getdevicedetails", {"WFDeviceDetail": "Current Brightness", "UUID": uid("initial")}),
                     intent("HandleConfiguredAppIntent", uid("begin"), appId=app_id, event=event,
                            currentBrightness=attachment(uid("initial"), "현재 밝기")),
                     conditional("operation-token", attachment(uid("begin"), "작업")),
                     run(attachment(uid("begin"), "작업"), uid("write"))]
            if event == "notification":
                window = text(attachment(uid("begin"), "알림 작업"))
                nodes += [intent("WaitForNotificationWindowIntent", uid("wait"), token=window),
                          action("is.workflow.actions.getdevicedetails", {"WFDeviceDetail": "Current Brightness", "UUID": uid("final")}),
                          intent("EndNotificationWindowIntent", uid("end"), token=window,
                                 currentBrightness=attachment(uid("final"), "현재 밝기"), brightnessUnit="fraction"),
                          conditional("restore-token", attachment(uid("end"), "되돌리기")),
                          run(attachment(uid("end"), "되돌리기"), uid("restore")),
                          conditional("restore-token", end=True)]
            nodes.append(intent("CompleteAutomationConnectionIntent", uid("connection-complete"),
                                token=text(attachment(uid("begin"), "연결 번호"))))
            nodes.append(conditional("operation-token", end=True))
            w["WFWorkflowActions"] = nodes
            workflows[name] = w
    return workflows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sign", action="store_true")
    parser.add_argument("--app", action="append", help="Limit generation to bundle IDs")
    parser.add_argument("--helper-only", action="store_true")
    parser.add_argument("--jobs", type=int, default=1, choices=range(1, 9))
    args = parser.parse_args()
    apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
    if args.app: apps = [app for app in apps if app["bundleId"] in args.app]
    if args.helper_only: apps = []
    seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
    unsigned = ROOT / "shortcuts/generated/targets"
    bundled = ROOT / "ios/App/ReelDim/Resources/AutomationTemplates"
    unsigned.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        pending = []
        for name, workflow in build(seed, apps).items():
            path = unsigned / f"{name}.unsigned.shortcut"
            data = plistlib.dumps(workflow, sort_keys=True)
            changed = not path.exists() or path.read_bytes() != data
            path.write_bytes(data)
            output = bundled / f"{name}.shortcut"
            if args.sign and changed and output.exists():
                output.unlink()  # A failed regeneration must never leave an older signed graph in the candidate.
            if args.sign and (changed or not output.exists()):
                pending.append((name, pool.submit(subprocess.run,
                    ["shortcuts", "sign", "--mode", "anyone", "--input", str(path), "--output", str(output)], check=True)))
        for name, result in pending:
            result.result()
            print(name, flush=True)


if __name__ == "__main__":
    main()
