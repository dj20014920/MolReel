#!/usr/bin/env python3
"""Build the reduce-white-point automations.

Each run asks MolReel one question ("should the filter be on now?") and then writes the answer with the
filter's own on/off action. There is no brightness read and no restore level, so the graph stays at one
app round trip regardless of how often it runs.

    Get Current App → WhitePoint (answer) → If answer ≥ 1 → Turn White Point On
                                             Otherwise → If answer ≥ 0 → Turn White Point Off

The on/off action parameters come from a device export made in Shortcuts on iPhone 12 Pro (2026-11-13):
turning on is `operation: turn`, turning off is `state: 0`. They are not interchangeable with `toggle`.

Signing sends only publisher-authored static templates to Apple's signing service.
"""
import argparse
import hashlib
import json
import pathlib
import plistlib

from generate_shortcuts import ROOT, action, attachment, identifier
from generate_target_shortcuts import MOLREEL, _base, _descriptor, _notification_trigger, sign

OUT = ROOT / "shortcuts/generated/targets"
BUNDLED = ROOT / "ios/App/ReelDim/Resources/WhitePointTemplates"
MANIFEST = ROOT / "shortcuts/generated/signed-whitepoint.json"

WHITE_POINT_ACTION = "com.apple.AccessibilityUtilities.AXSettingsShortcuts.AXToggleWhitePointIntent"


def _intent(descriptor, uid, event, **parameters):
    return action("app.reeldim.ios.WhitePointIntent", {
        "AppIntentDescriptor": {**descriptor, "AppIntentIdentifier": "WhitePointIntent"},
        "UUID": uid(event), "appId": "*", "event": event, **parameters})


def _if(uid, group, value, minimum):
    return action("is.workflow.actions.conditional", {
        "GroupingIdentifier": uid(group), "WFControlFlowMode": 0,
        "WFCondition": 3, "WFInput": {"Type": "Variable", "Variable": value}, "WFNumberValue": str(minimum)})


def _otherwise(uid, group):
    return action("is.workflow.actions.conditional",
                  {"GroupingIdentifier": uid(group), "WFControlFlowMode": 1})


def _end(uid, group):
    return action("is.workflow.actions.conditional",
                  {"GroupingIdentifier": uid(group), "WFControlFlowMode": 2})


def _white_point(uid, on):
    parameters = {"operation": "turn"} if on else {"state": 0}
    parameters["UUID"] = uid("on" if on else "off")
    return action(WHITE_POINT_ACTION, parameters)


def _body(descriptor, uid, answer, after_if):
    """Branch the prebuilt answer into the filter's explicit on/off actions."""
    return [
        _if(uid, "answer", answer, 1),
        _white_point(uid, on=True),
        _otherwise(uid, "answer"),
        _if(uid, "off-answer", answer, 0),
        _white_point(uid, on=False),
        _end(uid, "off-answer"),
        _end(uid, "answer"),
        *after_if,
    ]


def _trigger_output(name):
    return {"Value": {
        "Type": "TriggerOutput", "TriggerIdentifier": "WFNotificationTrigger",
        "Aggrandizements": [{"Type": "WFPropertyVariableAggrandizement", "PropertyName": name}],
    }}


def build(seed, apps):
    # Import one installed-app seed; people add their own installed apps in Shortcuts.
    apps = [app for app in apps if app["bundleId"] == "com.burbn.instagram"]
    assert len(apps) == 1, "Instagram seed missing from catalog"
    descriptor = _descriptor(seed)
    workflows = {}

    name = "MolReel-WP-Apps"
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
    nodes = [action("is.workflow.actions.getcurrentapp", {"UUID": uid("front")})]
    answer = attachment(uid("app"), "화이트 포인트")
    nodes.append(_intent(descriptor, uid, "app",
                         frontApp={"WFSerializationType": "WFTextTokenString", "Value": {
                             "string": "\ufffc",
                             "attachmentsByRange": {"{0, 1}": {
                                 "OutputUUID": uid("front"), "Type": "ActionOutput", "OutputName": "현재 앱"}}}},
                         triggerApp={"WFSerializationType": "WFTextTokenString", "Value": {
                             "string": "\ufffc", "attachmentsByRange": {"{0, 1}": {"Type": "ExtensionInput"}}}}))
    w["WFWorkflowActions"] = nodes + _body(descriptor, uid, answer, [])
    workflows[name] = w

    name = "MolReel-WP-Notifications"
    uid = lambda key, name=name: identifier(name + "." + key)
    w = _base(seed, name)
    w["WFWorkflowTriggers"] = [_notification_trigger(uid, [
        {"BundleIdentifier": app["bundleId"], "Name": app["name"]} for app in apps
    ])]
    answer = attachment(uid("notification"), "화이트 포인트")
    nodes = [action("is.workflow.actions.getcurrentapp", {"UUID": uid("front")}),
             _intent(descriptor, uid, "notification",
                     frontApp={"WFSerializationType": "WFTextTokenString", "Value": {
                         "string": "\ufffc", "attachmentsByRange": {"{0, 1}": {
                             "OutputUUID": uid("front"), "Type": "ActionOutput", "OutputName": "현재 앱"}}}},
                     triggerApp={"WFSerializationType": "WFTextTokenString", "Value": {
                         "string": "\ufffc", "attachmentsByRange": {"{0, 1}": _trigger_output("App")["Value"]}}},
                     notificationDate={"WFSerializationType": "WFTextTokenString", "Value": {
                         "string": "\ufffc", "attachmentsByRange": {"{0, 1}": _trigger_output("Date")["Value"]}}})]
    w["WFWorkflowActions"] = nodes + _body(descriptor, uid, answer, [])
    workflows[name] = w

    name = "MolReel-WP-Wake"
    uid = lambda key, name=name: identifier(name + "." + key)
    w = _base(seed, name)
    w["WFWorkflowTriggers"] = [_notification_trigger(uid, [MOLREEL])]
    answer = attachment(uid("wake"), "화이트 포인트")
    nodes = [_intent(descriptor, uid, "wake")]
    w["WFWorkflowActions"] = nodes + _body(descriptor, uid, answer, [])
    workflows[name] = w

    # The answer action must appear before the branch that reads it.
    for workflow in workflows.values():
        actions = workflow["WFWorkflowActions"]
        intents = [a for a in actions if a["WFWorkflowActionIdentifier"].startswith("app.reeldim.ios.")]
        branches = [a for a in actions if a["WFWorkflowActionIdentifier"] == WHITE_POINT_ACTION]
        assert len(intents) == 1 and len(branches) == 2, name
        assert intents[0]["WFWorkflowActionParameters"]["event"] in ("app", "notification", "wake")
        assert [b["WFWorkflowActionParameters"].get("operation") for b in branches] == ["turn", None]
        assert [b["WFWorkflowActionParameters"].get("state") for b in branches] == [None, 0]
    return workflows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sign", action="store_true")
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
    seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
    OUT.mkdir(parents=True, exist_ok=True)
    BUNDLED.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {}
    pending = []
    for name, workflow in build(seed, apps).items():
        path = OUT / f"{name}.unsigned.shortcut"
        data = plistlib.dumps(workflow, sort_keys=True)
        path.write_bytes(data)
        output = BUNDLED / f"{name}.shortcut"
        rebuild = args.force or manifest.get(name) != hashlib.sha256(data).hexdigest()
        if args.sign and rebuild and output.exists():
            output.unlink()
        if args.sign and (rebuild or not output.exists()):
            pending.append((name, hashlib.sha256(data).hexdigest(), path, output, workflow))
    for name, digest, source, output, workflow in pending:
        sign(source, output, workflow)
        manifest[name] = digest
        print(name, flush=True)
    if args.sign:
        MANIFEST.write_text(json.dumps(manifest, indent=1, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
