#!/usr/bin/env python3
"""Reusable Apple Shortcuts workflow blocks for MolReel's unified per-app shortcuts.

Every app-bound shortcut shares the same trigger/action building blocks so open/close/notify/icon
routing, dim/recheck protection, and undim live in one module instead of duplicated per generator.
"""
import copy
import sys
import pathlib

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from generate_shortcuts import ROOT, action, attachment, identifier  # noqa: E402
from generate_target_shortcuts import _intent, text  # noqa: E402

WHITE_POINT = "com.apple.AccessibilityUtilities.AXSettingsShortcuts.AXToggleWhitePointIntent"
DECIDE_INTENT = "DecideDimIntent"
DECIDE_OUTPUT_NAME = "화면 어둡게 판단"
RECHECK_SECONDS = 1  # whole seconds only: the editor shows 0.7 as "0"
NOTIFY_TRIGGER = "WFNotificationTrigger"
APP_TRIGGER = "WFAppInFocusTrigger"
NOTIFY_SEED = ROOT / "shortcuts/seeds/instagram-notification.wflow"


def wrapped(value):
    return {"Type": "Variable", "Variable": value}


def extension_input():
    return {"Value": {"Type": "ExtensionInput"}, "WFSerializationType": "WFTextTokenAttachment"}


def trigger_app_attachment():
    return {
        "WFSerializationType": "WFTextTokenAttachment",
        "Value": {
            "Type": "TriggerOutput",
            "TriggerIdentifier": NOTIFY_TRIGGER,
            "Aggrandizements": [{"Type": "WFPropertyVariableAggrandizement", "PropertyName": "App"}],
        },
    }


def trigger_prop_text(prop):
    return text({
        "Value": {
            "Type": "TriggerOutput",
            "TriggerIdentifier": NOTIFY_TRIGGER,
            "Aggrandizements": [{"Type": "WFPropertyVariableAggrandizement", "PropertyName": prop}],
        }
    })


def app_trigger(uid, app):
    return {
        "WFTriggerIdentifier": APP_TRIGGER,
        "WFTriggerUUID": uid("trigger.app"),
        "WFTriggerSerializedParameters": {
            "WFAppState": "both",
            "WFSelectedApps": [{"BundleIdentifier": app["bundleId"], "Name": app["name"]}],
        },
    }


def notify_trigger(uid, app, notif_seed):
    base = next(t for t in notif_seed["WFWorkflowTriggers"] if t["WFTriggerIdentifier"] == NOTIFY_TRIGGER)
    trigger = copy.deepcopy(base)
    trigger["WFTriggerUUID"] = uid("trigger.notify")
    trigger["WFTriggerSerializedParameters"]["SelectedApps"] = [
        {"BundleIdentifier": app["bundleId"], "Name": app["name"]}
    ]
    trigger["WFTriggerSerializedParameters"].pop("Conditions", None)
    return trigger


def conditional(uid, group, mode, *, condition=None, left=None):
    params = {"GroupingIdentifier": uid(group), "WFControlFlowMode": mode}
    if mode == 0:
        params["WFCondition"] = condition
        params["WFInput"] = left
    return action("is.workflow.actions.conditional", params)


def if_ge(uid, group, key, threshold, output_name=DECIDE_OUTPUT_NAME):
    return action("is.workflow.actions.conditional", {
        "GroupingIdentifier": uid(group),
        "WFControlFlowMode": 0,
        "WFCondition": 3,
        "WFInput": wrapped(attachment(uid(key), output_name)),
        "WFNumberValue": str(threshold),
    })


def app_condition(uid, group, left, app):
    """Modern If condition table with an app-object comparison."""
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


def white_point(uid, on, key="off"):
    return action(WHITE_POINT, {"operation": "turn"} if on else {"state": 0, "UUID": uid(key)})


def decide_intent(descriptor, uid, key, app_id, event, **extra):
    return _intent(descriptor, DECIDE_INTENT, uid(key), appId=app_id, event=event, **extra)


def dim_block(uid, prefix, app):
    """Turn White Point on, recheck after 1 s (handles direct A->B app switch race), and turn on again if still active."""
    still_group = f"{prefix}.still"
    front_key = f"{prefix}.front-again"
    return [
        white_point(uid, on=True),
        action("is.workflow.actions.delay", {"WFDelayTime": RECHECK_SECONDS, "UUID": uid(f"{prefix}.wait")}),
        action("is.workflow.actions.getcurrentapp", {"UUID": uid(front_key)}),
        app_condition(uid, still_group, wrapped(attachment(uid(front_key), "현재 앱")), app),
        white_point(uid, on=True),
        conditional(uid, still_group, 2),
    ]


def undim_block(uid, key="off"):
    return [white_point(uid, on=False, key=key)]
