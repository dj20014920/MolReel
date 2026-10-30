import Foundation
@testable import ReelDim
import ReelDimCore
@testable import ReelDimEngine
import XCTest

/// Manual, read-only look at the owner's real ledger after a live notification check.
/// Skipped unless the runner gets `TEST_RUNNER_REELDIM_LIVE_DUMP=1`. Never dispatches an event.
@MainActor
final class LiveLedgerDumpTests: XCTestCase {
    func testDumpRealLedger() throws {
        guard ProcessInfo.processInfo.environment["REELDIM_LIVE_DUMP"] == "1" else {
            throw XCTSkip("Ledger dump runs only on request.")
        }
        let engine = try Engine.requireShared()
        let state = try XCTUnwrap(try engine.store.loadState())
        let clock = DateFormatter()
        clock.dateFormat = "HH:mm:ss.SSS"
        print("DUMP now=\(clock.string(from: Date())) monotonic=\(SystemClock.monotonicMs()) lastAt=\(state.lastAt)")
        print("DUMP settings enabled=\(state.settings.enabled) target=\(state.settings.targetBrightness) bannerMs=\(state.settings.bannerVisibleMs)")
        print("DUMP readiness=\(state.readiness) suppressed=\(state.notificationDimSuppressed) entryHold=\(state.entryHoldTarget ?? "-") pending=\(state.pendingEntryTarget ?? "-")")
        print("DUMP session=\(String(describing: state.session))")
        for window in state.notificationWindows {
            print("DUMP window \(window.windowId) target=\(window.targetId) deadline=\(window.deadlineAt) overflow=\(window.overflow) op=\(window.operationId ?? "-")")
        }
        for entry in state.journal.suffix(12) {
            print("DUMP op \(entry.opId) session=\(entry.sessionId) type=\(entry.type) phase=\(entry.phase) issuedAt=\(entry.issuedAt ?? -1) patch=\(entry.patch) observed=\(String(describing: entry.observed))")
        }
        for record in try engine.diagnostics().prefix(60).reversed() {
            let time = clock.string(from: Date(timeIntervalSince1970: Double(record.wallClockMs) / 1000))
            print("DUMP diag \(time) \(record.code) \(record.sessionId ?? "")")
        }
        for (key, value) in try engine.store.automationRuns().sorted(by: { $0.key < $1.key }) {
            print("DUMP run \(key)=\(value)")
        }
    }
}
