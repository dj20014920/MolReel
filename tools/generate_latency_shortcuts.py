#!/usr/bin/env python3
"""Isolated 12 Pro comparison fixtures, never production templates.

Native is a non-dimming control: read brightness and write that same value.
Run only on an unlocked, awake display: iOS may report zero when the display is off.
It has no restoration state to lose; do not use it as a notification dimmer.
"""
import argparse
import copy
import json
import pathlib
import plistlib

from generate_shortcuts import ROOT, action, identifier
from generate_target_shortcuts import build, build_global, _base, _notification_trigger, _read_brightness, sign


def renamed(workflow, name):
    workflow = copy.deepcopy(workflow)
    replacements = {}
    for node in workflow["WFWorkflowActions"]:
        parameters = node["WFWorkflowActionParameters"]
        for key in ("UUID", "GroupingIdentifier"):
            if key in parameters:
                value = parameters[key]
                replacements[value] = identifier(name + "." + value)
    for trigger in workflow["WFWorkflowTriggers"]:
        value = trigger["WFTriggerUUID"]
        replacements[value] = identifier(name + "." + value)

    def walk(value):
        if isinstance(value, dict):
            return {key: walk(child) for key, child in value.items()}
        if isinstance(value, list):
            return [walk(child) for child in value]
        return replacements.get(value, value) if isinstance(value, str) else value

    workflow = walk(workflow)
    workflow["WFWorkflowName"] = name
    return workflow


def build_variants(seed, apps):
    variants = {
        "Latency-Baseline": build_global(seed, apps)["ReelDim-B-Notifications"],
        "Latency-Fast": build_global(seed, apps, notification_preflight=False)["ReelDim-B-Notifications"],
        "Latency-PerApp": build(seed, [next(app for app in apps if app["bundleId"] == "com.burbn.instagram")])[
            "Target-com.burbn.instagram-Notification"],
    }
    native = _base(seed, "Latency-Native")
    uid = lambda key: identifier("Latency-Native." + key)
    native["WFWorkflowTriggers"] = [_notification_trigger(uid, [
        {"BundleIdentifier": app["bundleId"], "Name": app["name"]} for app in apps
    ])]
    nodes = []
    current = _read_brightness(nodes, uid)
    nodes.append(action("is.workflow.actions.setbrightness", {"WFBrightness": current}))
    native["WFWorkflowActions"] = nodes
    variants["Latency-Native"] = native
    return {name: renamed(workflow, name) for name, workflow in variants.items()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--sign", action="store_true")
    args = parser.parse_args()
    seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
    apps = [app for app in json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
            if app["bundleId"] in ("com.burbn.instagram", "com.atebits.Tweetie2")]
    args.output.mkdir(parents=True, exist_ok=True)
    for name, workflow in build_variants(seed, apps).items():
        unsigned = args.output / (name + ".wflow")
        unsigned.write_bytes(plistlib.dumps(workflow, fmt=plistlib.FMT_BINARY))
        if args.sign:
            sign(unsigned, args.output / (name + ".shortcut"), workflow)
        print(name, len(workflow["WFWorkflowActions"]))


if __name__ == "__main__":
    main()
