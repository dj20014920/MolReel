#!/usr/bin/env python3
"""Generate the two "home mode" shortcuts (Pro).

MolReel never asks for location. iPhone's own "leave" and "arrive" automations run these shortcuts:

  Home-Leave   read the media volume -> tell MolReel "left home" -> set the volume MolReel answers (0), if any
               -> ask which phone mode to switch on -> Do Not Disturb on (2)
  Home-Arrive  read the media volume -> tell MolReel "arrived"   -> set the volume MolReel answers (the one from before)
               -> ask which phone mode to switch off -> Do Not Disturb off (2)

MolReel answers -1 for "leave the sound alone" and 0 for "leave the phone's mode alone". Only built-in Shortcuts
actions can change the volume or the phone's mode; an app cannot. The automation's place is left empty on purpose:
the user picks their home once after importing.

Phone-mode codes are `LeaveMode.code` in Pro.swift: 1 = silent mode, 2 = Do Not Disturb. The shortcut tests the highest
code first with "is greater than or equal to", so a shortcut that lacks a branch simply does nothing for that code.

Run: python3 tools/generate_home_shortcuts.py --sign
"""
import argparse
import hashlib
import json
import pathlib
import plistlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from generate_shortcuts import ROOT, action, attachment, identifier  # noqa: E402
from generate_target_shortcuts import _base, _conditional, _descriptor, _intent, sign  # noqa: E402

UNSIGNED = ROOT / "shortcuts/generated/home"
BUNDLED = ROOT / "ios/App/ReelDim/Resources/HomeTemplates"
MANIFEST = ROOT / "shortcuts/generated/signed-home.json"

# name -> (trigger, intent that takes the volume, intent that answers the phone mode, switch the mode on?, silent mode too?)
# The "-Silent" pair is for iPhones without the ring/silent switch (iPhone 15 Pro and later): only they have the
# "Set Silent Mode" action. The app imports that pair on those phones and the plain pair on the others.
SHORTCUTS = {
    "Home-Leave": ("WFLeaveLocationTrigger", "LeaveHomeIntent", "LeavePhoneModeIntent", True, False),
    "Home-Arrive": ("WFArriveLocationTrigger", "ArriveHomeIntent", "ArrivePhoneModeIntent", False, False),
    "Home-Leave-Silent": ("WFLeaveLocationTrigger", "LeaveHomeIntent", "LeavePhoneModeIntent", True, True),
    "Home-Arrive-Silent": ("WFArriveLocationTrigger", "ArriveHomeIntent", "ArrivePhoneModeIntent", False, True),
}
DND_CODE = "2"
SILENT_CODE = "1"
SILENT_MODE = "com.apple.ShortcutsActions.SetSilentModeAction"


def _at_least(uid, group, value, number):
    """`If <value> is greater than or equal to <number>`."""
    return action("is.workflow.actions.conditional", {
        "GroupingIdentifier": uid(group), "WFControlFlowMode": 0, "WFCondition": 3,
        "WFInput": {"Type": "Variable", "Variable": value}, "WFNumberValue": number})


def _silent_mode(uid, on):
    # Identifier and descriptor as iPhone 16 Pro (iOS 27.2) saves the action; on/off uses the same two keys as the
    # other system toggles this project already ships (Reduce White Point in generate_launcher_shortcuts.py).
    state = {"operation": "turn"} if on else {"state": 0}
    return action(SILENT_MODE, {**state, "UUID": uid("silent"), "AppIntentDescriptor": {
        "TeamIdentifier": "0000000000", "BundleIdentifier": "com.apple.ShortcutsActions",
        "Name": "ShortcutsActions", "AppIntentIdentifier": "SetSilentModeAction"}})


def _do_not_disturb(uid, on):
    # No focus named = Do Not Disturb. "Turned Off" keeps it on until the arriving shortcut (or the user) ends it.
    parameters = {"Enabled": True, "AssertionType": "Turned Off"} if on else {"Enabled": False}
    return action("is.workflow.actions.dnd.set", {**parameters, "UUID": uid("dnd")})


def build_one(seed, name):
    trigger, intent, mode_intent, on, silent = SHORTCUTS[name]
    uid = lambda key: identifier(name + "." + key)
    w = _base(seed, name)
    w["WFWorkflowTriggers"] = [{
        "WFTriggerIdentifier": trigger,
        "WFTriggerUUID": uid("trigger"),
        "WFTriggerSerializedParameters": {},
    }]
    volume = attachment(uid("volume"), "현재 음량")
    answer = attachment(uid("ask"), "음량")
    mode = attachment(uid("mode"), "휴대폰 모드")
    w["WFWorkflowActions"] = [
        action("is.workflow.actions.getdevicedetails", {"WFDeviceDetail": "Current Volume", "UUID": uid("volume")}),
        _intent(_descriptor(seed), intent, uid("ask"), volume=volume),
        _conditional(uid, "set", answer),
        action("is.workflow.actions.setvolume", {"WFVolume": answer, "UUID": uid("set-volume")}),
        _conditional(uid, "set", end=True),
        _intent(_descriptor(seed), mode_intent, uid("mode")),
        _at_least(uid, "dnd", mode, DND_CODE),
        _do_not_disturb(uid, on),
    ]
    if silent:
        # Otherwise (the answer was below 2): silent mode when it is at least 1.
        w["WFWorkflowActions"] += [
            action("is.workflow.actions.conditional", {"GroupingIdentifier": uid("dnd"), "WFControlFlowMode": 1}),
            _at_least(uid, "silent-mode", mode, SILENT_CODE),
            _silent_mode(uid, on),
            _conditional(uid, "silent-mode", end=True),
        ]
    w["WFWorkflowActions"].append(_conditional(uid, "dnd", end=True))
    return w


def build(seed):
    return {name: build_one(seed, name) for name in SHORTCUTS}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sign", action="store_true")
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
    UNSIGNED.mkdir(parents=True, exist_ok=True)
    BUNDLED.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {}
    for name, workflow in build(seed).items():
        data = plistlib.dumps(workflow, sort_keys=True)
        source = UNSIGNED / f"{name}.unsigned.shortcut"
        source.write_bytes(data)
        output = BUNDLED / f"{name}.shortcut"
        digest = hashlib.sha256(data).hexdigest()
        if args.sign and (args.force or manifest.get(name) != digest or not output.exists()):
            sign(source, output, workflow)
            manifest[name] = digest
            print(name, flush=True)
    if args.sign:
        MANIFEST.write_text(json.dumps(manifest, indent=1, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
