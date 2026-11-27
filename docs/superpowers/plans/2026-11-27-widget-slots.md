# Widget Slots Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the user choose what each widget tile shows, in the app (default layout for every widget) and per widget (long-press edit), on iPhone and Android, with "all automatic" reproducing today's widget exactly.

**Architecture:** One pure resolver per platform turns (layout of 8 slot codes, optional per-widget overrides, the app list, Pro yes/no) into the tiles to draw. The widget view, the in-app editor and the per-widget editor only read and write slot codes. Storage is a small file beside the existing state (iOS App Group JSON, Android SharedPreferences).

**Tech Stack:** Swift 6 / SwiftUI / WidgetKit `AppIntentConfiguration` / AppIntents (iOS 27), Kotlin / Compose / `AppWidgetProvider` + RemoteViews (minSdk 29).

**Spec:** `docs/superpowers/specs/2026-11-27-widget-slots-design.md`

## Global Constraints

- A layout is exactly 8 slots; the small widget uses the first 4, the medium all 8 (2 rows; 2 or 4 columns).
- Slot codes, identical on both platforms and in storage: `auto`, `all`, `quiet`, `add`, `empty`, `app:<target id>`. Per-widget override adds `follow` (= use the app's layout for that slot). Any unknown code, a list that is not 8 long, or an unreadable file reads as 8 × `auto`.
- All `auto` (the default) must draw the same tiles as today: ALL, then apps in list order, `+` in the leftover tiles, and with Pro the going-out tile last.
- The feature is free. A going-out tile without Pro, and an app waiting for Pro, show a lock and open the paywall (`molreel://pro` / existing paywall intent).
- Widget kind stays `AutoDimWidget`; Android provider classes stay `DimWidgetSmall` / `DimWidgetMedium`. Widgets already on a home screen must look unchanged after the update.
- New user-visible text exists in all 17 languages on both platforms. iOS: add keys to `ios/App/ReelDim/Localizable.xcstrings` (written with `json.dumps(ensure_ascii=False, indent=2) + "\n"`, never re-sorted) and `i18n/ios-<tag>.json`; do not run `tools/apply_ios_i18n.py`.
- No commits, branches, stashes or resets: the owner commits only on request. No source edits outside the files a task names.
- Browser work uses the existing Aside only; never install a browser binary. Stop your own background processes when done.
- Disk is short (about 4 GB free): delete your own xcresult bundles and DerivedData when a task ends.

## Review Focus

1. Stored layout is damaged (not JSON, 5 items, unknown code) → the widget shows the default layout, never a blank widget. (Task 1, Task 2, Task 6 tests)
2. A slot names an app the user later removed from the list → that slot behaves as `auto`. (Task 1, Task 6 tests)
3. A widget placed before the update has no stored configuration → it draws exactly as before. (Task 3 device check, Task 7 emulator check)
4. A free user picks the going-out tile → a locked tile that opens the paywall, not a dead switch. (Task 3, Task 7)
5. The same app chosen in two slots, or every slot chosen by hand with none left `auto` → both tiles work; no going-out tile is forced in. (Task 1, Task 6 tests)

---

### Task 1: iOS core rule

**Files:**
- Create: `ios/ReelDimCore/Sources/ReelDimCore/WidgetLayout.swift`
- Test: `ios/ReelDimCore/Tests/ReelDimCoreTests/WidgetLayoutTests.swift`

**Interfaces:**
- Produces:

```swift
public enum WidgetSlot: Equatable, Sendable, Hashable {
    case auto, all, app(String), quiet, add, empty
    public init?(code: String)      // "auto" | "all" | "quiet" | "add" | "empty" | "app:<id>"; nil otherwise
    public var code: String
}
public enum WidgetItem: Equatable, Sendable { case all, app(String), quiet, add, empty }
public struct WidgetLayout: Equatable, Sendable, Codable {   // encodes as a JSON array of 8 codes
    public static let count = 8
    public private(set) var slots: [WidgetSlot]               // always 8
    public init()                                             // 8 × .auto
    public init(codes: [String])                              // anything invalid → init()
    public var codes: [String]
    public var isDefault: Bool
    public mutating func set(_ slot: WidgetSlot, at index: Int)
    /// `overrides`: 8 entries, nil = follow this layout. Wrong length → self.
    public func overlaid(by overrides: [WidgetSlot?]) -> WidgetLayout
    /// The first `count` tiles. `apps` = target ids in list order. `quiet` = Pro is active.
    public func items(count: Int, apps: [String], quiet: Bool) -> [WidgetItem]
}
```

- [ ] **Step 1: Write the failing tests** (Swift Testing, suite `WidgetLayout`), with `apps = ["a","b","c","d","e","f","g","h"]`:

```swift
#expect(WidgetLayout().items(count: 4, apps: ["a","b"], quiet: false) == [.all, .app("a"), .app("b"), .add])
#expect(WidgetLayout().items(count: 4, apps: apps, quiet: true) == [.all, .app("a"), .app("b"), .quiet])
#expect(WidgetLayout().items(count: 8, apps: ["a"], quiet: true) == [.all, .app("a"), .add, .add, .add, .add, .add, .quiet])
#expect(WidgetLayout().items(count: 8, apps: [], quiet: false) == [.all] + Array(repeating: .add, count: 7))
// chosen slots stay put; auto fills around them and skips what was chosen
var l = WidgetLayout(); l.set(.app("c"), at: 0); l.set(.all, at: 3)
#expect(l.items(count: 4, apps: apps, quiet: false) == [.app("c"), .app("a"), .app("b"), .all])
// removed app → auto
var r = WidgetLayout(); r.set(.app("gone"), at: 1)
#expect(r.items(count: 4, apps: ["a"], quiet: false) == [.all, .app("a"), .add, .add])
// chosen quiet shows without Pro (the view locks it) and is not added twice with Pro
var q = WidgetLayout(); q.set(.quiet, at: 1)
#expect(q.items(count: 4, apps: ["a","b","c"], quiet: false) == [.all, .quiet, .app("a"), .app("b")])
#expect(q.items(count: 4, apps: ["a","b","c"], quiet: true) == [.all, .quiet, .app("a"), .app("b")])
// nothing automatic left: no forced tiles; duplicates allowed
#expect(WidgetLayout(codes: ["app:a","app:a","empty","add","all","quiet","empty","empty"])
    .items(count: 4, apps: apps, quiet: true) == [.app("a"), .app("a"), .empty, .add])
// damaged input
#expect(WidgetLayout(codes: ["all","nope"]) == WidgetLayout())
#expect(WidgetLayout(codes: Array(repeating: "wat", count: 8)) == WidgetLayout())
#expect((try? JSONDecoder().decode(WidgetLayout.self, from: Data("[\"all\"]".utf8))) == WidgetLayout())
// per-widget overrides
var base = WidgetLayout(); base.set(.app("b"), at: 0)
let over: [WidgetSlot?] = [nil, .empty, nil, nil, nil, nil, nil, nil]
#expect(base.overlaid(by: over).codes == ["app:b","empty","auto","auto","auto","auto","auto","auto"])
#expect(base.overlaid(by: [.all]) == base)
// round trip
#expect(WidgetLayout(codes: base.codes) == base)
#expect(!base.isDefault && WidgetLayout().isDefault)
```

- [ ] **Step 2:** Run `cd ios/ReelDimCore && swift test --filter WidgetLayout`. Expected: does not compile (`WidgetLayout` undefined).
- [ ] **Step 3: Implement.** Resolution order inside `items`: (1) take the first `count` slots; a `.app(id)` whose id is not in `apps` becomes `.auto`; (2) the automatic sequence is `.all` unless an `.all` slot is among those `count` slots, then every app not named by an `.app` slot among them, in order; (3) if `quiet` is true and no `.quiet` slot is among them, the last `.auto` position becomes `.quiet`; (4) the remaining `.auto` positions take the sequence left to right, then `.add`. Decoding never throws for a JSON array of strings: it goes through `init(codes:)`.
- [ ] **Step 4:** Run the same command. Expected: all `WidgetLayout` tests pass. Then `swift test` whole package: no regression (existing 23 Pro tests + core tests pass).

### Task 2: iOS storage

**Files:**
- Create: `ios/App/ReelDim/Engine/WidgetLayoutFile.swift`
- Modify: `ios/App/project.yml` (widget target `sources`: add `ReelDim/Engine/WidgetLayoutFile.swift`)
- Test: `ios/App/DeviceTests/WidgetLayoutFileTests.swift`

**Interfaces:**
- Consumes: `WidgetLayout` (Task 1), `SharedStore.containerURL`.
- Produces: `enum WidgetLayoutFile { static func load() -> WidgetLayout; @discardableResult static func save(_ layout: WidgetLayout) -> Bool }` — file `widget.json` in the App Group, with the same DEBUG `testURL` and `REELDIM_UI_TEST_STORE` temp-file rules as `ProFile` (file name suffix `-widget.json`).

- [ ] **Step 1:** Tests: save then load returns the same layout; a missing file and a file containing `garbage` both load as `WidgetLayout()`.
- [ ] **Step 2:** Run the DeviceTests target on the "iPhone 18 Pro" simulator filtered to `WidgetLayoutFileTests`; expect a compile failure.
- [ ] **Step 3:** Implement, mirroring `ProFile.swift` (load/save only). Run `xcodegen` in `ios/App`.
- [ ] **Step 4:** Re-run; expect pass.

### Task 3: iOS widget draws from the layout and gains "Edit Widget"

**Files:**
- Create: `ios/App/ReelDim/Intents/WidgetSlotsIntent.swift` (compiled into the app and the widget extension; add to both in `project.yml`)
- Modify: `ios/App/ReelDimWidget/ReelDimWidget.swift`

**Interfaces:**
- Consumes: Tasks 1–2.
- Produces: `struct WidgetSlotChoice: AppEntity` (`id` = a slot code or `"follow"`; display name localized; `static let follow`), `struct WidgetSlotQuery: EntityQuery` (suggested: follow, auto, all, quiet, add, empty, then one per target from the shared ledger with its label), `struct WidgetSlotsIntent: WidgetConfigurationIntent` with eight optional parameters `slot1 … slot8` titled "칸 1" … "칸 8", `var overrides: [WidgetSlot?]`, and a `parameterSummary` that lists only `slot1…slot4` when the widget family is `.systemSmall`.

- [ ] **Step 1:** Before coding, confirm in Apple's current WidgetKit documentation that a `StaticConfiguration` can be replaced by an `AppIntentConfiguration` of the same `kind` with already-placed widgets receiving the intent's default values, and the exact `When(widgetFamily:…)` spelling for iOS 27. Write the finding (with the page title) in `reports/pro-ios-2026-11-27/README.md`. If the documentation says placed widgets are lost, stop and report: the owner decides.
- [ ] **Step 2:** `AutoDimWidget` becomes `AppIntentConfiguration(kind: "AutoDimWidget", intent: WidgetSlotsIntent.self, provider: …)`; the provider becomes an `AppIntentTimelineProvider` keeping today's timeline policy. `AutoDimEntry.targets` holds every target (drop `prefix(7)`), and gains `layout: WidgetLayout` = `WidgetLayoutFile.load().overlaid(by: configuration.overrides)`.
- [ ] **Step 3:** The view's `cells` become `entry.layout.items(count: columns * 2, apps: entry.targets.map(\.id), quiet: entry.quiet != nil)` mapped to tiles. New drawing cases: `.empty` → clear tile of the same size, hidden from accessibility; `.quiet` while `entry.quiet == nil` → the going-out symbol greyed with the same lock badge as a locked app, `Link` to `molreel://pro`. Existing tile drawing is otherwise untouched.
- [ ] **Step 4:** Build the app for the simulator; run existing UI tests `ReelDimUITests` and `ProUITests`: all pass.
- [ ] **Step 5 (device, with the owner's phone unlocked):** install over the existing app on the 16 Pro; the widget already on the home screen shows the same tiles as before; long-press → "위젯 편집" lists 칸 1–4 (small) or 1–8 (medium); choosing "비워 두기" for 칸 2 empties that tile only. Evidence under `reports/pro-qa-16pro-2026-11-27/`.

### Task 4: iOS in-app "위젯 꾸미기" screen

**Files:**
- Create: `ios/App/ReelDim/UI/WidgetLayoutView.swift`
- Modify: `ios/App/ReelDim/UI/SettingsView.swift` (one `NavigationLink` row "위젯 꾸미기", identifier `settings-widget-layout`)
- Test: `ios/App/UITests/WidgetLayoutUITests.swift`; extend `LayoutSafetyTests.testProScreensStayReachableInLargeTextAndLongTranslations` with this screen.

**Interfaces:**
- Consumes: Tasks 1–2; `AppModel.state.settings.targets`, `model.hasPro`.
- Produces: `struct WidgetLayoutView: View`. Accessibility identifiers: tiles `widget-slot-0 … widget-slot-7`, choices `widget-choice-<code>`, reset `widget-layout-reset`.

- [ ] **Step 1: UI tests (fail first).** With the `REELDIM_UI_TEST_TWO_APPS` fixture: open Settings → 위젯 꾸미기; tile 0 reads "ALL"; tap tile 1 → choose `widget-choice-empty` → tile 1 reads "비워 두기"; relaunch the app → still "비워 두기"; tap `widget-layout-reset` → tile 1 shows the first app again.
- [ ] **Step 2: Implement.** A 4 × 2 preview of the resolved tiles (what the medium widget shows), the first two columns marked as the small widget; under each tile its chosen slot name when it is not `auto`. Tapping a tile opens a list: 자동, 전체 스위치, 외출 모드, 앱 추가, 비워 두기, then the apps. Every change saves with `WidgetLayoutFile.save` and calls `WidgetCenter.shared.reloadAllTimelines()`. Reset is disabled while `layout.isDefault`. Footer: the small-widget sentence and the long-press hint from the copy table.
- [ ] **Step 3:** Run `WidgetLayoutUITests` and `LayoutSafetyTests` on the simulator: pass.

### Task 5: iOS copy in 17 languages

**Files:** `ios/App/ReelDim/Localizable.xcstrings`, `i18n/ios-<tag>.json` (15 files), `i18n/pro/ios-widget-source.json` (new: Korean → English).

| Korean key | English |
|---|---|
| 위젯 꾸미기 | Customize Widget |
| 칸을 눌러 넣을 것을 골라 주세요. | Tap a tile to choose what goes there. |
| 작은 위젯은 앞의 네 칸을 써요. | The small widget uses the first four tiles. |
| 위젯을 길게 눌러 ‘위젯 편집’을 고르면 그 위젯만 다르게 꾸밀 수 있어요. | Touch and hold a widget and choose Edit Widget to set up just that one. |
| 자동 | Automatic |
| 전체 스위치 | All Apps Switch |
| 외출 모드 | Away Mode |
| 비워 두기 | Leave Empty |
| 앱 설정 따르기 | Same as in the App |
| 기본 배치로 되돌리기 | Reset to Default |
| 칸 %lld | Tile %lld |
| 앱 | Apps |
| 칸마다 넣을 것을 고를 수 있어요. | Choose what each tile shows. |

("앱 추가" already exists.) The last row replaces the widget gallery description only if the old one no longer fits; otherwise leave the description as it is.

- [ ] **Step 1:** Add the keys and translations without touching existing entries; verify with a script that the diff of `Localizable.xcstrings` adds keys only and that every new key has all 16 non-Korean languages.
- [ ] **Step 2:** Re-run `LayoutSafetyTests` (Arabic, German, Russian, Thai, Korean): pass.

### Task 6: Android rule and storage

**Files:**
- Create: `android/app/src/main/kotlin/app/reeldim/WidgetLayout.kt`
- Modify: `android/app/src/main/kotlin/app/reeldim/WidgetCells.kt`, `Prefs.kt`
- Test: `android/app/src/test/kotlin/app/reeldim/WidgetLayoutTest.kt`; update `WidgetCellsTest.kt`

**Interfaces:**
- Produces:

```kotlin
object WidgetLayout {
    const val COUNT = 8
    val DEFAULT: List<String>                                  // 8 × "auto"
    fun clean(codes: List<String>?): List<String>              // invalid → DEFAULT
    fun overlaid(base: List<String>, overrides: List<String>?): List<String>   // "follow" keeps base; wrong length → base
    /** Slot kinds for the first [count] tiles: "all" | "quiet" | "add" | "empty" | "app:<id>". */
    fun items(codes: List<String>, count: Int, apps: List<String>, quiet: Boolean): List<String>
}
// WidgetCells.of(columns, apps, off, locked, away, layout: List<String> = WidgetLayout.DEFAULT): List<WidgetCell>
// WidgetCell gains: data object Empty; Away gains `locked: Boolean = false`
// Prefs: var widgetLayout: List<String>; fun widgetOverride(id: Int): List<String>?;
//        fun setWidgetOverride(id: Int, codes: List<String>?)   // null removes it
```

- [ ] **Step 1:** Port every assertion of Task 1's test to `WidgetLayoutTest.kt` (same inputs, same expected lists as codes). Add to `WidgetCellsTest`: `of(2, apps, off, locked, away = null)` with the default layout equals today's expected lists (the existing assertions must pass unchanged); a chosen `quiet` with `away == null` yields `Away(on = false, mode = LeaveMode.SOUND-equivalent default, locked = true)`.
- [ ] **Step 2:** Run `./gradlew testDebugUnitTest --tests 'app.reeldim.WidgetLayoutTest' --tests 'app.reeldim.WidgetCellsTest'`; expect compile failure.
- [ ] **Step 3:** Implement with the same four-step resolution as Task 1. `Prefs` stores the app layout under `widgetLayout` as a JSON array string and overrides under `widgetOverride.<id>`.
- [ ] **Step 4:** Run all unit tests: the 53 existing plus the new ones pass.

### Task 7: Android widget, editor screen and per-widget settings

**Files:**
- Create: `android/app/src/main/kotlin/app/reeldim/ui/WidgetLayoutScreen.kt`, `ui/WidgetConfigActivity.kt`
- Modify: `DimWidget.kt`, `ui/Screens.kt` (one settings row "위젯 꾸미기"), `AndroidManifest.xml`, `res/xml/widget_small.xml`, `res/xml/widget_medium.xml`, 17 × `strings.xml`

**Interfaces:**
- Consumes: Task 6.
- Produces: `@Composable fun WidgetLayoutScreen(widgetId: Int?, columns: Int, onDone: () -> Unit)` — `widgetId == null` edits the app layout; otherwise that widget's override, with "앱 설정 따르기" as the extra first choice.

- [ ] **Step 1:** `DimWidget` draws each widget id separately: `build(context, columns, widgetId)` uses `WidgetLayout.overlaid(prefs.widgetLayout, prefs.widgetOverride(widgetId))`; `Empty` hides the tile's content and click; a locked `Away` shows the lock and opens the paywall; `onDeleted` removes the override.
- [ ] **Step 2:** Both widget XML files gain `android:configure="app.reeldim.ui.WidgetConfigActivity"` and `android:widgetFeatures="reconfigurable|configuration_optional"`; the manifest declares the activity (exported, `android.appwidget.action.APPWIDGET_CONFIGURE`). The activity reads `EXTRA_APPWIDGET_ID`, shows `WidgetLayoutScreen`, and on done returns `RESULT_OK` with the id and refreshes the widget.
- [ ] **Step 3:** Strings: the Task 5 table (same Korean and English), all 17 `values*/strings.xml`.
- [ ] **Step 4:** `./gradlew testDebugUnitTest assembleDebug lintDebug`: pass, no new lint errors.
- [ ] **Step 5 (AVD `molreel_pro17`):** place a small and a medium widget → same tiles as before the change; app → 설정 → 위젯 꾸미기 → set tile 2 to 비워 두기 → both widgets change; long-press the medium widget → reconfigure → set tile 2 to an app → only that widget differs; reboot the emulator → both keep their layout; remove the widget → its override key is gone. Evidence under `reports/pro-android-2026-11-27/` (shots + log), results appended to its README as PASS / FAIL / NOT_RUN. Samsung hardware: NOT_RUN.

### Task 8: Records

- [ ] Append to `reports/pro-plan-2026-11-27.md` a section "12. 위젯 꾸미기" with what was built, test counts, device results and anything NOT_RUN. Update `release/store-1.3.0.json` what's-new text only if the owner asks.
