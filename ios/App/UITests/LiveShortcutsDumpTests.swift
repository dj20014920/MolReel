import XCTest

/// Manual helper on the owner's iPhone, skipped unless the runner gets `TEST_RUNNER_REELDIM_LIVE_SHORTCUTS=1`.
/// Deletes the stale Instagram banner shortcut in Shortcuts, then opens MolReel's real home
/// (no reset launch arguments) and prints both screens.
final class LiveShortcutsDumpTests: XCTestCase {
    private let staleName = "MolReel - 인스타그램 - 알림이 올 때"

    func testDumpAutomations() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["REELDIM_LIVE_SHORTCUTS"] == "1" else { throw XCTSkip("Shortcuts dump runs only on request.") }
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        shortcuts.activate()
        if env["REELDIM_LIVE_SHORTCUTS_DELETE"] == "1" {
            let cell = shortcuts.cells.matching(NSPredicate(format: "label BEGINSWITH %@", staleName)).firstMatch
            for _ in 0..<4 where !cell.exists {
                let back = shortcuts.buttons.matching(NSPredicate(format: "identifier == 'BackButton' AND label == '뒤로'")).firstMatch
                let all = shortcuts.staticTexts["모든 단축어"].firstMatch
                if back.exists { back.tap() } else if all.exists { all.tap() }
                sleep(1)
            }
            XCTAssertTrue(cell.waitForExistence(timeout: 5), shortcuts.debugDescription)
            cell.press(forDuration: 1.2)
            let delete = shortcuts.buttons["삭제"].firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: 5), shortcuts.debugDescription)
            delete.tap()
            let confirm = shortcuts.buttons.matching(NSPredicate(format: "label CONTAINS '삭제'")).firstMatch
            if confirm.waitForExistence(timeout: 3) { confirm.tap() }
            sleep(1)
            XCTAssertFalse(cell.exists)
        }
        let app = XCUIApplication()
        app.activate()
        sleep(2)
        if env["REELDIM_LIVE_SHORTCUTS_CONFIRM"] == "1" {
            shortcuts.activate()
            let add = shortcuts.buttons["단축어 추가"].firstMatch
            if add.waitForExistence(timeout: 3) { add.tap(); sleep(3) }
            let editor = shortcuts.buttons["편집기"].firstMatch
            if editor.exists { editor.tap(); sleep(2) }
            let expand = shortcuts.buttons["확장"].firstMatch
            if expand.exists { expand.tap(); sleep(1) }
            print("AFTER-ADD\n\(shortcuts.debugDescription)")
            let automation = shortcuts.switches["자동화"].firstMatch
            if automation.exists, "\(automation.value ?? "")" == "0" {
                // The row's own tap does not flip it; the knob sits at the trailing edge.
                automation.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
                sleep(1)
                if "\(automation.value ?? "")" == "0" { automation.switches.firstMatch.tap(); sleep(1) }
                print("AUTOMATION-SWITCH value=\(automation.value ?? "-")")
            }
            return
        }
        print("APP-DUMP\n\(app.debugDescription)")
    }
}
