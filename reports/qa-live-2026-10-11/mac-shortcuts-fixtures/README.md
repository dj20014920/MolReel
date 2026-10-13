# Mac native Shortcuts trigger fixtures — 2026-10-11

**Final cleanup:** All three authorized live QA workflows were deleted; the exact seven original name/UUID pairs remain. Coordinator-created Shortcuts PID 73173 was verified and gracefully quit. All fixture artifacts remain archived. See [cleanup evidence and final ownership](cleanup/README.md). Earlier handback states below are historical.

**Both native macOS trigger templates survived export → native import → export. Decoded plist objects are exactly equal, including trigger UUIDs, parameters and comment-only actions. Imported automations defaulted OFF; explicit activation was separately verified. This is Mac evidence only, not an iPhone or Instagram result.**

Environment: macOS 27.0.1 / 26A434; Shortcuts workflow client 5037.0.19; coordinator-owned app PID 73173. No production source, iPhone, simulator, Instagram, private Shortcuts database, browser, agent, or Keychain access. Workspace is not a Git repository. Read `/Users/dj/AGENTS.md` and `reports/shortcuts_integration_plan_2026-10-11.md`.

## Fixtures and actual serialized shape

| Artifact | Native GUI configuration | Extracted plist |
| --- | --- | --- |
| [mac-notification-native.shortcut](mac-notification-native.shortcut) | Disk Utility notification; Title contains `REELDIM_QA_NO_MATCH_20261011`; comment only | [notification-decoded/Shortcut.xml.plist](notification-decoded/Shortcut.xml.plist) |
| [mac-app-open-close-native.shortcut](mac-app-open-close-native.shortcut) | Digital Color Meter opens **or** closes; comment only | [app-decoded/Shortcut.xml.plist](app-decoded/Shortcut.xml.plist) |

Notification observed record, under top-level `WFWorkflowTriggers`:

```json
{
  "WFTriggerIdentifier": "WFNotificationTrigger",
  "WFTriggerUUID": "0473EB65-A6BD-4714-9536-C96B4D1F4476",
  "WFTriggerSerializedParameters": {
    "SelectedApps": {
      "BundleIdentifier": "com.apple.DiskUtility",
      "Name": "디스크 유틸리티",
      "TeamIdentifier": "0000000000"
    },
    "Conditions": {
      "WFSerializationType": "WFContentPredicateTableTemplate",
      "Value": {
        "WFActionParameterFilterPrefix": 1,
        "WFActionParameterFilterTemplates": [{
          "Values": {"Title": "REELDIM_QA_NO_MATCH_20261011"},
          "Operator": 0,
          "Property": "Title",
          "Removable": true
        }],
        "WFContentPredicateBoundedDate": false
      }
    }
  }
}
```

App observed record:

```json
{
  "WFTriggerIdentifier": "WFAppInFocusTrigger",
  "WFTriggerUUID": "939D9C0A-650F-4696-A37A-AB01BF684B3F",
  "WFTriggerSerializedParameters": {
    "WFSelectedApps": {
      "BundleIdentifier": "com.apple.DigitalColorMeter",
      "Name": "디지털 컬러 측정기",
      "TeamIdentifier": "0000000000"
    },
    "WFAppState": "both"
  }
}
```

The app fixture includes both open and close events in **one native trigger**. The initial pass did not inspect separate open-only/close-only or Message/body values. The [follow-up](FOLLOWUP.md) now provides actual native opened/closed enum and clean Body filter exports. Neither Apple app's team ID is evidence for Instagram's team ID. Inherited `WFWorkflowTypes: ["Watch"]` and minimum client version 900 come from the original harmless comment seed; they are not demonstrated trigger requirements.

## Native round trip and activation

1. Authored actual Automation library entries in the authorized source editor, UUID `3B3603A0-4002-458B-953E-D134DD3B1798`, window 3011. Body remained a single `is.workflow.actions.comment` action, with text `ReelDim import QA. No brightness changes or messages.` No action execution or real event arrival was tested.
2. Configuring required parameters enabled the newly authored automation. Expanded native controls showed Automation ON and Notify OFF. Exported using **File → Export… → Anyone → Save** to `/tmp`, then copied the unchanged signed files here. Anyone export uses Apple's iCloud validation, as stated in the native sheet.
3. Turned the source automation OFF before opening its exported file. Native import preview showed filename-derived QA name and **Add Shortcut**. Clicked Add; no replacement was requested and no activation/permission prompt appeared in this Mac session. Opened the exact new name using `shortcuts view`.
4. Both imported editors retained app, trigger and comment. Notification retained Title/contains/value; app retained **열리거나 닫힐 때** (opens or closes). Both showed **자동화가 꺼져 있음** (automation is off). Expanded trigger arrow showed Automation OFF.
5. Clicked that **Automation** toggle once. OFF became ON; Notify OFF appeared. No further confirmation sheet appeared. This verifies the Mac editor activation control, not actual trigger execution or permissions on another device.
6. Re-exported each imported shortcut through the same native menu, then switched each imported automation OFF again. See [notification activation](notification-reimport-explicitly-enabled.png), [app activation](app-reimport-explicitly-enabled.png), [notification final OFF](notification-final-disabled.png), and [app final OFF](app-final-disabled.png).

[roundtrip-comparison.json](roundtrip-comparison.json) reports exact equality of triggers, actions **and entire decoded plist** for both fixtures, with no changed top-level keys. Re-exported signed containers differ in hash, as expected for fresh signed exports; decoded content is identical. [manifest.json](manifest.json) records signed file sizes and SHA-256 hashes. Round-trip files: [notification](mac-notification-roundtrip.shortcut), [app](mac-app-roundtrip.shortcut). Original binary `Shortcut.wflow`, readable XML plist and trigger JSON are retained in each `*-decoded/` folder.

Neither decoded export contained a persisted enabled/notify state field. Exporting an enabled source did not enable its imported copy in this session.

## Decoding provenance

Only these owned exports were decoded. For AEA1: little-endian auth-data length at byte 8; plist at `[12:12+length]`; DER leaf from `SigningCertificateChain[0]`. Converted that public certificate to PEM public key with `openssl x509 -inform DER -in leaf.der -pubkey -noout`. Then:

```sh
aea decrypt -i own.shortcut -o own.aar -sign-pub public.pem
aa extract -i own.aar -d own-decoded
```

Decoded payload is AppleArchive; extraction produces `Shortcut.wflow`. Parsed it with Python `plistlib`, wrote readable XML/JSON, and compared decoded dictionaries. No guessed keys, binary reverse engineering, private DB, credentials, or Keychain lookup.

## Ownership and handback

- Original `ReelDim QA Import 20261011`, UUID `3B3603A0-4002-458B-953E-D134DD3B1798`, window 3011: temporary triggers removed; restored to original single comment. [Restored editor](original-source-restored.png).
- Imported `ReelDim QA Mac Notification 20261011`, UUID `E4CFB99B-ADAA-47C1-B53F-AE3C818A8A37`, window 3109: retained **OFF** for coordinator inspection of the native notification template and activation UI.
- Imported `ReelDim QA Mac App Open Close 20261011`, UUID `DB49DEA8-9CA3-42C0-A49F-3D36BB098172`, window 3162: retained **OFF** for coordinator inspection of the both-events template and activation UI.

The latter two are newly owned QA copies, not any of the user's pre-existing seven. Remove only these exact QA copies after the coordinator no longer needs native review. Original editor is frontmost; app PID 73173 remains alive. No other shortcut was edited or deleted. No agent/terminal/background worker was created.

Remaining validation belongs to the coordinator: iPhone trigger preservation and activation, installed AppIntent descriptors, verified reel Message filter, Instagram app identity, separate B/C event configuration, and real automation arrival/brightness execution. Mac round-trip success does not establish any of those.


## Serializer follow-up

See [FOLLOWUP.md](FOLLOWUP.md) for native opened/closed enum values, clean notification Body contains, and the never-run built-in brightness/If/Wait fixture. It also records the current imported-copy states and cleanup; these supersede the initial GUI handback state where applicable.
