# Native serializer follow-up — 2026-10-11

**Final cleanup:** All three authorized live QA workflows were deleted; the exact seven original name/UUID pairs remain. Coordinator-created Shortcuts PID 73173 was verified and gracefully quit. All fixture artifacts remain archived. See [cleanup evidence and final ownership](cleanup/README.md). Earlier handback states below are historical.

**Urgent serializer gaps resolved from actual Mac GUI exports:** `WFAppState` is `opened` for open-only and `closed` for close-only; notification Message maps to `Body`. A new untriggered built-in brightness/If/Wait workflow was also authored and exported **without execution**. No production source, AppIntent, iPhone, simulator, Instagram, agent, browser or private DB operations.

| Native export | Exact observed parameter | Decoded content |
| --- | --- | --- |
| [Open-only](mac-app-open-only-native.shortcut) | `WFAppInFocusTrigger` → `WFTriggerSerializedParameters.WFAppState: "opened"` | [plist](mac-app-open-only-native-decoded/Shortcut.xml.plist) |
| [Close-only](mac-app-close-only-native.shortcut) | Same trigger → `WFAppState: "closed"` | [plist](mac-app-close-only-native-decoded/Shortcut.xml.plist) |
| [Clean Message contains](mac-notification-message-clean-native.shortcut) | `WFNotificationTrigger` → `Conditions.Value.WFActionParameterFilterTemplates[0]` has `Property: "Body"`, `Operator: 0`, `Values: {"Body": "REELDIM_QA_NO_MATCH_20261011"}` | [plist](mac-notification-message-clean-native-decoded/Shortcut.xml.plist) |
| [Built-ins — NEVER RUN](mac-builtin-brightness-never-run-native.shortcut) | Current brightness → If ≥0 → Set Brightness from same output → Wait 1 → End If; no trigger | [plist](mac-builtin-brightness-never-run-native-decoded/Shortcut.xml.plist) |

All trigger exports were authored/exported while OFF. Open/close were selected from the real native enum menu. Both reuse the prior Digital Color Meter app descriptor (`com.apple.DigitalColorMeter`, native Name, `TeamIdentifier: "0000000000"`). Native Message UI label is **메시지**; its value input is **본문**. Notification app remains Disk Utility. This does not establish Instagram's app descriptor or a reel-sharing filter.

The two app variants share trigger UUID `939D9C0A-650F-4696-A37A-AB01BF684B3F` because they were exported by changing the same owned trigger. Notification variants share `0473EB65-A6BD-4714-9536-C96B4D1F4476`. They are serialization samples; simultaneous independent installation of variants sharing a UUID was not tested. [followup-triggers.json](followup-triggers.json) contains exact full records.

Changing a populated Title filter directly to Message left both Title and Body in the native `Values` dictionary, while `Property` became Body. This observed version is retained as [mac-notification-message-native.shortcut](mac-notification-message-native.shortcut). Removed that owned filter row, added a fresh row, selected Message before entering the marker, and re-exported. **Use the clean Message fixture above**, whose Values contains only Body. Other predicate fields remain `Removable: true`, `WFActionParameterFilterPrefix: 1`, `WFContentPredicateBoundedDate: false`, wrapper `WFSerializationType: "WFContentPredicateTableTemplate"`.

## Exact built-in serialization

The newly owned workflow was seeded by importing a uniquely named copy of the previously authorized, signed comment-only seed, then all requested actions/parameters were authored through the native editor. It has no `WFWorkflowTriggers`. [Native editor screenshot](builtin-never-run-native-editor.png). A warning comment precedes the five requested records.

1. `is.workflow.actions.getdevicedetails`: `WFDeviceDetail: "Current Brightness"`, `UUID: "0679A6FE-A63D-4A31-92A9-2489532A59AD"`.
2. `is.workflow.actions.conditional`: `WFCondition: 3` (native ≥ menu), `WFNumberValue: "0"` **string**, `WFControlFlowMode: 0`, `GroupingIdentifier: "8F699249-DD2A-495D-B7B0-659726DA469F"`. `WFInput` is `{Type: "Variable", Variable: <attachment>}`.
3. `is.workflow.actions.setbrightness`: `WFBrightness: <attachment>` directly, without the If input's Type/Variable wrapper.
4. `is.workflow.actions.delay`: `WFWorkflowActionParameters: {}`. Native UI displays **1초** (1 second); default Wait duration is omitted in this export. An explicit duration parameter key was not inspected or guessed.
5. `is.workflow.actions.conditional`: `WFControlFlowMode: 2`, same GroupingIdentifier, `UUID: "F6BFA90A-F317-4608-AD3C-F7831B263ACC"`. No Else record.

The same attachment is used in the If and brightness records:

```json
{
  "Value": {
    "OutputUUID": "0679A6FE-A63D-4A31-92A9-2489532A59AD",
    "Type": "ActionOutput",
    "OutputName": "현재 밝기"
  },
  "WFSerializationType": "WFTextTokenAttachment"
}
```

[builtin-actions.json](builtin-actions.json) preserves all actual records. Parsed-file assertions verified action order, no triggers, both references targeting Get Device Details' UUID, comparison/threshold, and matching If/End grouping. No runtime read, numeric unit interpretation, brightness write, Wait execution or condition evaluation occurred. No Mac AppIntent was inserted.

## Validation and handback

All new exports were decoded using their included public signing certificate → PEM public key → `aea decrypt` → `aa extract` → `plistlib`, following the previous report. Binary `.wflow`, XML plist and full workflow JSON are retained in each new `*-decoded/` directory. [manifest.json](manifest.json) now includes all signed export hashes. These follow-up variants were exported/decoded only; they were **not newly reimported**. Earlier Title/both variants' exact native round-trip evidence remains valid for those earlier immutable artifacts.

- Original `ReelDim QA Import 20261011` / UUID `3B3603A0-4002-458B-953E-D134DD3B1798`: unchanged, comment-only; frontmost at handback.
- Existing owned imported app copy / UUID `DB49DEA8-9CA3-42C0-A49F-3D36BB098172`: restored to **both**, **OFF**. [Current evidence](app-followup-restored-both-off.png).
- Existing owned imported notification copy / UUID `E4CFB99B-ADAA-47C1-B53F-AE3C818A8A37`: now **clean Body marker**, **OFF**. This intentionally supersedes its earlier Title GUI state; earlier Title exported files remain unchanged. [Current evidence](notification-followup-body-off.png).
- New `ReelDim QA Mac Builtin Brightness NEVER RUN 20261011` / UUID `FC9EFFD0-FC5F-4E41-BA4F-890A51996AC1`, editor window 3329: **never run**. After export/decoded verification, deleted only this exact new QA workflow via its library context menu → Delete and exact-name confirmation. Library count returned 11→10 and this owned name disappeared. Artifact retained for coordinator generator work; no live brightness workflow left behind.

Other seven shortcuts were not edited/deleted. PID 73173 remains alive. No new agent, TUI, browser or background worker. iPhone adaptation/import/activation/real trigger verification remains the coordinator's separate responsibility.
