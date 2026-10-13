# ReelDim Shortcuts integration plan — 2026-10-11

> Historical investigation before installer implementation. Completed templates, actual notification-to-dim/restore evidence, platform limitations, and remaining regression gates are now documented in [qa-live-2026-10-11/README.md](qa-live-2026-10-11/README.md). The blockers below describe the earlier inspected state.

Read-only investigation; only this report is written. Read `/Users/dj/AGENTS.md`, project README/spec/contracts, Shortcuts instructions, iPhone review and live Instagram report, and the actual iOS intent/engine/UI call paths. Existing folder has no Git repository: branch/HEAD/index unavailable. No iPhone or Mac Shortcuts UI control, account database reads, production source edits, builds/tests, signing/import/execution, or further agents. Public web documents were read through existing Aside; its Instagram tab was not attached or operated.

## Immediate blockers

1. **The recorded production installation is not provisioned:** [runtime-before-after.json](live-instagram-2026-10-11/runtime-before-after.json) has `NEEDS_SETUP`, `A,B,C,TEST`, zero successful automation records, no candidate/session, ON/15%/45s. This explains why automatic dimming cannot start under that state; zero records alone cannot establish whether shortcuts exist or are enabled. The 29/29 native/UI tests used injected Instagram events and do not prove production A/B/C operation. These are historical captures, not a new device inspection.
2. **The first real push was a message request, not a reel-share notification.** [Live report](live-instagram-2026-10-11/README.md) therefore does not establish a usable reel filter. User now reports request acceptance; treat that as new information, not proof of a subsequent reel push. Coordinator needs a fresh permitted reel notification after acceptance, plus a normal DM negative control.
3. **Onboarding supplies instructions, not installable workflows.** `shortcuts/` contains only README; no workflow generator or `.shortcut` template was found there or in `tools/`. `SetupView.swift` asks for manual construction. Source has six discoverable App Intents, but no `AppShortcutsProvider`; the existing device build metadata has `autoShortcuts: []`. Action availability and automatic workflow installation are different requirements.

## Exact engine behavior and setup order

`Model.swift:213` requires ON + READY + no recovery-required session. `Engine.swift:216–244` recomputes READY from successful A/B/C/TEST records. `AutomationIntents.swift:30–81` dispatches each A/B/C event **before** recording its run. Thus a setup A can register as run while its candidate is rejected as `CANDIDATE_IGNORED_NOT_READY`; the event that completes setup is not replayed. Complete all four checks, confirm READY, then obtain a **new** reel push. Do not seed SQLite or mark READY just because import succeeded.

TEST is the production app's explicit brightness check, not a fourth installable automation. At a baseline sufficiently above target (>1 percentage point), it must confirm both actual dimming and restoration. Isolated regression tests do not set the production TEST record. Existing unresolved recovery must be resolved through the app before starting another test.

READY only establishes that each intent reached the app once and its app brightness test passed. B/C record success even when no token is returned; this does not verify their downstream Set Brightness/ACK blocks, trigger configuration, immediate execution, or continued enablement. A manually run action also cannot prove a notification filter.

## Workflows the publisher must provide

- **A:** Instagram notification, Message contains a verified narrow reel-sharing phrase → `RecordReelCandidateIntent` (no brightness write).
- **B:** Instagram opened → read current brightness → `BeginInstagramEntryIntent` → save returned string as `op`.
- **C:** Instagram closed → same body, using `BeginInstagramExitIntent`.
- **B/C body, maximum two operations:** if `op` nonempty, `ValidateOperationIntent(op)` → if number ≥0, Set Brightness → Wait 1s → fresh brightness read → `AcknowledgeOperationIntent(op, freshReading)` → replace `op` with returned next token. Perform the same guarded block once more for a restore queued during an in-flight dim. Never retry the issued token or feed the target/old reading into ACK. Keep token variables distinct from numeric brightness outputs.

Begin/exit/ACK input units must explicitly match Get Device Details (fraction or percent). Validation output is **always 0–1**, including restore values; input-unit selection does not change it. Verify Set Brightness's numeric interpretation separately and convert only if that device action requires it. Capture baseline/readbacks, not screenshot exposure. `openAppWhenRun=false` is in source and build metadata; actual absence of a foreground switch remains unverified. Avoid dialogs/Quick Look in production B/C.

## Requested edge cases

| User action / event | Expected iOS behavior |
|---|---|
| Already inside Instagram; raise/dismiss banner; move to DM/chat | Internal navigation supplies no new app-open event. A ignores candidates when tracked Instagram foreground is true (`LATE_CANDIDATE`) or a session exists. No new dim is expected; an existing DIMMED session normally remains until an observed exit/external change. |
| Dismiss notification while outside Instagram, then open via icon/DM within 45s | iOS has no notification-dismissal event in this adapter. A valid candidate may survive; B may dim. This is the documented false-positive limitation, not proof of notification tapping. |
| Open after 45s, no candidate, or brightness already ≤15% | No new write. Candidate is consumed on entry regardless of outcome; ≤15% is BYPASSED, never brightened. Exactly 45,000ms is permitted. |
| B arrives before A; A is delayed until Instagram is foreground | No retroactive dim or candidate for next entry. Inspect `ENTRY_WITHOUT_CANDIDATE` / `LATE_CANDIDATE`. |
| Exit/OFF overlaps dim | Validate blocks cancelled, unissued writes. An already issued write needs fresh ACK; returned restore token must be processed. Unknown/unchanged readback protects the ledger as RECOVERY_REQUIRED. |
| User changes brightness; automatic brightness changes it | No continuous enforcement. Restore respects an observed external value outside ±0.01; equal/near-target user changes cannot reliably be distinguished. System automatic brightness remains enabled as configured. |
| Notification/Control Center overlay or lock | Whether iOS27 emits app closed/opened is still a device QA gate. Do not infer exit solely from a swipe. A missed C can leave dimming until a subsequent cleanup; opening ReelDim triggers cleanup, so it also changes the measurement context. |

Coordinator QA should separately log trigger arrival, token issuance, post-write reading, restore reading, and screen switches. A successful positive case needs READY → fresh reel notification while outside Instagram → A before B within 45s → actual ≤15% readback → real exit/C → baseline readback. Also run foreground/dismissal/normal-DM negatives. No real case was executed in this investigation.

## Public tooling evidence

Installed `/usr/bin/shortcuts --help` exposes only run/list/view/sign. `/usr/share/man/man1/shortcuts.1` directs creation/editing to the Shortcuts app. Help calls were read; no user shortcut listing or app launch occurred. A bundled Apple gallery `.wflow` is a plist with `WFWorkflowActions`, `WFWorkflowActionIdentifier`, parameter dictionaries and UUID references. Seven bundled samples contain no top-level trigger/automation keys. This is useful structure evidence, **not** an iOS27 notification/app-trigger schema or public serialization API. ReelDim's `extract.actionsdata` gives intent names/parameters, not complete workflow encoding.

Supported signing syntax, for future publisher use with a valid authored input (not run here):

```sh
# Own-device/private QA; local signature
shortcuts sign --mode people-who-know-me --input A.unsigned.shortcut --output A.shortcut
# General distribution; notarizes through iCloud
shortcuts sign --mode anyone --input A.unsigned.shortcut --output A.shortcut
```

Apply independently to B/C. Signing provides integrity/import eligibility, not correct trigger semantics, activation, or execution. Do not upload a private seed for notarization without checking its contents. Do not modify signed bytes and expect the signature to remain valid.

## Addendum — app-driven installation is the product requirement

**Recommended direction: publisher-authored, signed A/B/C templates offered by the app, with system-controlled import/activation consent. Customers should not assemble action blocks. Silent installation of notification/app automations is not established by the inspected public API. Trigger-preserving iOS27 template import remains a concrete validation blocker, not a proven impossibility.**

### What is actually supported

| Mechanism | Evidence / scope |
|---|---|
| Automatic App Shortcut registration | [Apple App Shortcuts](https://developer.apple.com/documentation/appintents/app-shortcuts) says compiler-described App Shortcuts become available on app installation. [AppShortcutsProvider](https://developer.apple.com/documentation/appintents/appshortcutsprovider) supplies preconfigured intents. This can remove action-discovery setup; it does not express A/B/C's combined system-action/token workflow or install its triggers. |
| iOS27 unified automation editor / notification filter | [WWDC26 session 310](https://developer.apple.com/videos/play/wwdc2026/310/), 1:15–3:14, explicitly describes automations inside the shortcut editor and notification-from-app filtering. This agrees with the project device UI report. The transcript does **not** establish trigger preservation on export/import or automatic activation. |
| Signed file / iCloud sharing | [Apple sharing guide](https://support.apple.com/ko-kr/guide/shortcuts/apdf01f8c054/9.0/ios/26) documents editor Share → Options → File → Anyone / People Who Know Me → Save to Files, and name menu → Export File. Recipients add the shortcut through the system UI. “Anyone” sends a copy to Apple for validation; private sharing can include author contact data. The page currently selects **iOS26**, so it cannot alone settle new iOS27 trigger behavior. |
| URL / shortcut navigation | [Apple URL guide](https://support.apple.com/ko-kr/guide/shortcuts/apda283236d7/9.0/ios/26) documents `shortcuts://create-shortcut`, which opens the editor. It does not encode our action graph or install A/B/C. `ShortcutsLink` opens this app's App Shortcuts page. Use a real published iCloud share link or an exported signed file for import; no undocumented import URL is required by this plan. |

The installed environment is **Xcode27.0 (27A266a), iPhoneOS27.0 SDK**. Its public `AppIntents.swiftinterface` at `/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS27.0.sdk/System/Library/Frameworks/AppIntents.framework/Modules/AppIntents.swiftmodule/arm64e-apple-ios.swiftinterface` defines `AppShortcutsProvider` at 10728 and `AppShortcut.init(intent:phrases:...)` at 10930. No workflow/automation installer was found in the inspected interface. New iOS27 `RunSystemShortcutIntent` (3638) runs a `SystemShortcut`; its public surface does not accept a file/action graph/trigger specification. It is not evidence of an arbitrary installer. SDK27 `INVoiceShortcutCenter` exposes Siri shortcut retrieval/suggestions; `INUIAddVoiceShortcutViewController` is a user setup sheet, not a notification/app-trigger installer. This is a scoped API inspection, not proof that every possible iOS27 API was searched.

Mac Shortcuts' shipped metadata includes Create Shortcut (empty shortcut), Generate Shortcut (Apple Intelligence text generation), and Create iCloud Link. Their presence is not a callable third-party iOS installer contract, nor proof of deterministic A/B/C generation. No such action was run.

### Concrete publisher workflow and minimum customer flow

1. **Publisher/coordinator authors once on iOS27**, with the current ReelDim build installed: create B's guarded body above, duplicate it for C and replace the entry intent, then create A with the verified notification filter. Add the actual unified Automation entries to each workflow. This is template production, not customer setup. Avoid account names, credentials, stored baseline, tokens, or synced storage in the templates; leave operational state in ReelDim's device-local SQLite.
2. **Export through native Share → File**, initially private QA; alternatively use Export File where present. Preserve the exported container unchanged. The public guide supports ordinary shortcut export; availability and contents for a new trigger-bearing workflow must be checked on iOS27. If native export is already signed, distribute that file; only use the signing CLI for a valid unsigned/old-format input. Do not assume a signed container is a directly editable plist.
3. **Prove one trigger-bearing round trip before building a generator:** import a harmless publisher test workflow containing a unified app trigger and no brightness write; inspect retained trigger/app/run-mode and observe a real trigger. Then verify the notification variant and its filter. Record import permission/activation prompts, whether imported automation is disabled, and any need to select the app. Repeat with complete B/C variable bindings and the installed App Intents. The coordinator owns this UI/device QA; none was performed here.
4. **If preservation succeeds**, publish immutable signed A/B/C files (or real iCloud links). Future ReelDim onboarding opens **Install C → Install B → Install A**; the customer reviews/Adds and grants any system-required activation/notification permission, then returns for the production TEST and real positive/negative checks. Offer first-use language selection or verified import questions only if the trigger filter can be configured that way. Three independent imports are the conservative plan; one bundle/one consent sheet is unproven. Add `AppShortcutsProvider` separately for useful app actions, not as a substitute for the imports. These are future changes, not source edits made here.
5. **If triggers are omitted or import needs customers to recreate them**, the current artifact path does not meet the automatic-install requirement. Report that exact iOS27 result. Action-only templates plus manually recreated triggers are a partial fallback, not completion. Do not hardcode guessed `WF...Trigger` keys or use private Shortcuts databases/APIs to claim success.

For generating many variants, the smallest reliable route is unchanged native exports first. A later offline generator should use an actual iOS27 trigger-bearing seed, known intent encoding and magic-variable references, then re-sign and repeat native import/activation tests. The currently inspected gallery plists and intent metadata are insufficient to author those new trigger records from scratch. **No functional signed A/B/C artifact, successful import, or real automatic brightness execution was created or observed in this investigation.**

Public-document limit: Google search in Aside hit a bot challenge; investigation continued through Apple links/site search and official WWDC transcript. No alternative browser or download was used. The older guide's version mismatch is explicitly retained; the current WWDC evidence establishes the new editor, but does not fill the missing export/activation proof.
