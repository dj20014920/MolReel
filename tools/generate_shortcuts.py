#!/usr/bin/env python3
"""Build publisher-owned iOS 27 workflows from a native Instagram notification seed.

The seed must be an exported/decoded workflow, not a private Shortcuts database.
Signing uploads these static templates (never a device journal) to Apple's service.
Import and activation still require system-controlled user consent.
"""
import argparse
import copy
import pathlib
import plistlib
import subprocess
import uuid

ROOT = pathlib.Path(__file__).resolve().parents[1]
NAMESPACE = uuid.UUID("90a7b0b7-cba6-40bd-a54a-7a6c54ca9ca5")


def identifier(name):
    return str(uuid.uuid5(NAMESPACE, name)).upper()


def attachment(action_id, name):
    return {"Value": {"OutputUUID": action_id, "Type": "ActionOutput", "OutputName": name},
            "WFSerializationType": "WFTextTokenAttachment"}


def action(kind, parameters=None):
    return {"WFWorkflowActionIdentifier": kind, "WFWorkflowActionParameters": parameters or {}}


def build(seed, phrase):
    if not phrase.strip():
        raise ValueError("An empty phrase could match unrelated notifications")
    trigger = next(t for t in seed["WFWorkflowTriggers"] if t["WFTriggerIdentifier"] == "WFNotificationTrigger")
    instagram = trigger["WFTriggerSerializedParameters"]["SelectedApps"]
    if instagram["BundleIdentifier"] != "com.burbn.instagram":
        raise ValueError("The native seed must select Instagram")
    record = next(a for a in seed["WFWorkflowActions"] if a["WFWorkflowActionIdentifier"].endswith(".RecordReelCandidateIntent"))
    descriptor = record["WFWorkflowActionParameters"]["AppIntentDescriptor"]
    if descriptor["BundleIdentifier"] != "app.reeldim.ios":
        raise ValueError("Unexpected intent bundle")

    def base(name):
        return {"WFWorkflowName": name, "WFWorkflowClientVersion": seed["WFWorkflowClientVersion"],
                "WFWorkflowMinimumClientVersion": seed["WFWorkflowMinimumClientVersion"],
                "WFWorkflowMinimumClientVersionString": seed["WFWorkflowMinimumClientVersionString"],
                "WFWorkflowIcon": copy.deepcopy(seed["WFWorkflowIcon"]),
                "WFWorkflowTypes": copy.deepcopy(seed["WFWorkflowTypes"]), "WFQuickActionSurfaces": [], "WFWorkflowImportQuestions": [],
                "WFWorkflowInputContentItemClasses": [], "WFWorkflowOutputContentItemClasses": [],
                "WFWorkflowHasShortcutInputVariables": False, "WFWorkflowHasOutputFallback": False}

    def intent(kind, node, **parameters):
        return action("app.reeldim.ios." + kind, {
            "AppIntentDescriptor": {**descriptor, "AppIntentIdentifier": kind},
            "UUID": node, **parameters})

    a = base("ReelDim-A-Notification")
    notification = copy.deepcopy(trigger)
    notification["WFTriggerUUID"] = identifier("A.trigger")
    notification["WFTriggerSerializedParameters"]["Conditions"] = {
        "WFSerializationType": "WFContentPredicateTableTemplate",
        "Value": {"WFActionParameterFilterPrefix": 1, "WFContentPredicateBoundedDate": False,
                  "WFActionParameterFilterTemplates": [{"Property": "Body", "Operator": 0,
                      "Values": {"Body": phrase}, "Removable": True}]}}
    a["WFWorkflowTriggers"] = [notification]
    a["WFWorkflowActions"] = [intent("RecordReelCandidateIntent", identifier("A.record"))]
    workflows = {a["WFWorkflowName"]: a}

    for letter, mode, kind, name in [("B", "opened", "BeginInstagramEntryIntent", "ReelDim-B-Entry"),
                                      ("C", "closed", "BeginInstagramExitIntent", "ReelDim-C-Restore")]:
        w = base(name)
        w["WFWorkflowTriggers"] = [{"WFTriggerIdentifier": "WFAppInFocusTrigger",
            "WFTriggerUUID": identifier(letter + ".trigger"),
            "WFTriggerSerializedParameters": {"WFAppState": mode, "WFSelectedApps": copy.deepcopy(instagram)}}]
        nodes = []

        def uid(suffix):
            return identifier(letter + "." + suffix)

        def reading(suffix):
            node = uid(suffix)
            nodes.append(action("is.workflow.actions.getdevicedetails", {"WFDeviceDetail": "Current Brightness", "UUID": node}))
            return attachment(node, "현재 밝기")

        def condition(group, value, number=False, end=False):
            params = {"GroupingIdentifier": uid(group), "WFControlFlowMode": 2 if end else 0}
            if end:
                params["UUID"] = uid(group + ".end")
            if not end:
                params.update(WFCondition=3 if number else 100, WFInput={"Type": "Variable", "Variable": value})
                if number:
                    params["WFNumberValue"] = "0"
            nodes.append(action("is.workflow.actions.conditional", params))

        initial = reading("initial-reading")
        nodes.append(intent(kind, uid("begin"), currentBrightness=initial, brightnessUnit="fraction"))

        def guarded_write(token, index):
            prefix = f"write-{index}"
            condition(prefix + ".token", token)
            # String parameters need attributed text; numeric attachments leave them unset.
            text_token = {"WFSerializationType": "WFTextTokenString", "Value": {
                "string": "\ufffc", "attachmentsByRange": {"{0, 1}": token["Value"]}}}
            target = attachment(uid(prefix + ".validate"), "밝기 바꾸기 전에 확인")
            nodes.append(intent("ValidateOperationIntent", uid(prefix + ".validate"), token=text_token))
            condition(prefix + ".allowed", target, number=True)
            nodes.append(action("is.workflow.actions.setbrightness", {"WFBrightness": target}))
            # Native export uses the default one-second delay with an empty parameter dictionary.
            nodes.append(action("is.workflow.actions.delay"))
            observed = reading(prefix + ".readback")
            nodes.append(intent("AcknowledgeOperationIntent", uid(prefix + ".ack"), token=text_token,
                                observedBrightness=observed, brightnessUnit="fraction"))
            if index == 1:
                guarded_write(attachment(uid(prefix + ".ack"), "밝기 바꾼 결과 알려주기"), 2)
            condition(prefix + ".allowed", None, end=True)
            condition(prefix + ".token", None, end=True)

        guarded_write(attachment(uid("begin"), "Instagram을 열었을 때" if letter == "B" else "Instagram을 나갔을 때"), 1)
        w["WFWorkflowActions"] = nodes
        workflows[name] = w
    return workflows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seed", type=pathlib.Path, required=True)
    parser.add_argument("--reel-phrase", required=True, help="Actual verified notification Message phrase; use a no-match marker for import QA")
    parser.add_argument("--sign", action="store_true", help="Notarize static workflows for Anyone and place signed files in the app bundle resources")
    parser.add_argument("--english-notification", action="store_true", help="Generate only the English notification variant, leaving the live-tested Korean A and B/C unchanged")
    args = parser.parse_args()
    workflows = build(plistlib.loads(args.seed.read_bytes()), args.reel_phrase)
    if args.english_notification:
        workflows = {"ReelDim-A-Notification-English": workflows["ReelDim-A-Notification"]}
    unsigned = ROOT / "shortcuts/generated"
    bundled = ROOT / "ios/App/ReelDim/Resources/AutomationTemplates"
    unsigned.mkdir(parents=True, exist_ok=True)
    bundled.mkdir(parents=True, exist_ok=True)
    for name, workflow in workflows.items():
        path = unsigned / f"{name}.unsigned.shortcut"
        path.write_bytes(plistlib.dumps(workflow, sort_keys=True))
        if args.sign:
            subprocess.run(["shortcuts", "sign", "--mode", "anyone", "--input", str(path),
                            "--output", str(bundled / f"{name}.shortcut")], check=True)
        print(path.relative_to(ROOT))


if __name__ == "__main__":
    main()
