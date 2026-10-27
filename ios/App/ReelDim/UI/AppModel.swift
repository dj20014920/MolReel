import Observation
import ReelDimCore
import ReelDimEngine
import UIKit

@MainActor
@Observable
final class AppModel {
    private(set) var state: RuntimeState
    private(set) var diagnostics: [DiagnosticRecord] = []
    private(set) var runs: [String: Int64] = [:]
    private(set) var screenBrightness: Double?
    private(set) var testRunning = false
    private(set) var testMessage: String?
    private(set) var testRecoveryPending = false
    private(set) var testRecoveryLevel: Int?
    private var recovering = false
    var isBusy: Bool { testRunning || recovering }
    var lastError: String?
    private(set) var persistenceError: String?
    var canUseEngine: Bool { engine != nil && persistenceError == nil }

    private var engine: Engine?
    private let engineLoader: () throws -> Engine
    private let screenActuator: Actuator

    init(engine: Engine? = nil,
         actuator: Actuator = ScreenBrightness.actuator,
         engineLoader: @escaping () throws -> Engine = Engine.requireShared) {
        self.engine = engine
        self.engineLoader = engineLoader
        self.screenActuator = actuator
        state = Self.emptyState(installationId: engine?.installationId ?? "unavailable")
        if engine == nil { retryEngine() }
        else { refresh() }
    }

    var recoveryPercent: Int? {
        if testRecoveryPending { return testRecoveryLevel.map { Int((Level.fraction($0) * 100).rounded()) } }
        guard let session = state.session, let base = session.baseline,
              session.applied.level != nil || session.state == .recoveryRequired else { return nil }
        return Int((Level.fraction(base.level) * 100).rounded())
    }

    func refresh() {
        guard let engine else { return }
        do {
            try loadSavedState(from: engine)
        } catch {
            markPersistenceFailure(error)
        }
        let brightness = screenActuator.read().flatMap { $0.isFinite && (0...1).contains($0) ? $0 : nil }
        if screenBrightness != brightness { screenBrightness = brightness }
    }

    func retryEngine() {
        guard !isBusy else { return }
        do {
            if engine == nil { engine = try engineLoader() }
            guard let engine else { return }
            try loadSavedState(from: engine)
            persistenceError = nil
            lastError = nil
        } catch {
            markPersistenceFailure(error)
        }
        screenBrightness = screenActuator.read().flatMap { $0.isFinite && (0...1).contains($0) ? $0 : nil }
    }

    private func loadSavedState(from engine: Engine) throws {
        let savedState = try engine.store.loadState()
        let savedDiagnostics = try engine.diagnostics()
        let savedRuns = try engine.store.automationRuns()
        let snapshot = try engine.store.brightnessTestSnapshot()

        let nextState = savedState ?? Self.emptyState(installationId: engine.installationId)
        if state != nextState { state = nextState }
        if diagnostics != savedDiagnostics { diagnostics = savedDiagnostics }
        if runs != savedRuns { runs = savedRuns }
        let pending = snapshot != nil
        if testRecoveryPending != pending { testRecoveryPending = pending }
        let recoveryLevel = snapshot.flatMap {
            $0.installationId == engine.installationId && (0...10_000).contains($0.level) ? $0.level : nil
        }
        if testRecoveryLevel != recoveryLevel { testRecoveryLevel = recoveryLevel }
    }

    private func markPersistenceFailure(_ cause: Error) {
        let message: String
        if let cause = cause as? EngineInitializationError {
            switch cause {
            case .keychainUnlockRequired:
                message = String(localized: "MolReel이 기기 정보에 접근할 수 없어요. iPhone 잠금을 한 번 해제한 뒤 다시 시도해 주세요.")
            case .keychainUnavailable:
                message = String(localized: "MolReel이 기기 정보에 접근할 수 없어요. iPhone 잠금을 한 번 해제한 뒤 다시 시도해 주세요.")
            case .savedStateUnavailable:
                message = Self.savedStateErrorMessage
            }
        } else {
            message = Self.savedStateErrorMessage
        }
        persistenceError = message
        lastError = message
    }

    private static var savedStateErrorMessage: String {
        String(localized: "MolReel이 저장된 되돌리기 기록을 열지 못해서 밝기를 바꾸지 않았어요. iPhone 잠금을 풀고 다시 시도해 주세요. 계속되면 설정과 기록을 지우지 말고 지금 밝기를 그대로 두세요.")
    }

    /// A view-only safe value; it is never persisted or used to construct an Engine.
    private static func emptyState(installationId: String) -> RuntimeState {
        RuntimeState(platform: .ios, installationId: installationId, epoch: "unavailable")
    }

    @discardableResult
    private func accept(_ result: EngineResult) -> Bool {
        guard result.didCommit else {
            markPersistenceFailure(EngineInitializationError.savedStateUnavailable)
            return false
        }
        state = result.state
        refresh()
        return true
    }

    /// Opening ReelDim only cleans up a missed exit or interrupted test; it never starts a preview.
    func becameActive() {
        guard !isBusy, canUseEngine, let engine else { return }
        recovering = true
        defer { recovering = false; refresh() }
        do {
            let hadInterruptedTest = try engine.store.testSnapshot() != nil
            if try engine.restoreBrightnessTest(actuator: screenActuator) == false {
                lastError = String(localized: "밝기를 되돌리지 못했어요. 아래에서 이전 밝기로 되돌리거나 지금 밝기를 유지해 주세요.")
            } else if hadInterruptedTest {
                lastError = nil
                testMessage = String(localized: "중단된 확인을 마치고 이전 밝기로 돌아왔어요.")
            }
            guard accept(engine.dispatch(.otherAppForegroundConfirmed, actuator: screenActuator, foregroundTargetAtStart: noTarget)) else { return }
            engine.reevaluateReadiness()
        } catch {
            markPersistenceFailure(error)
        }
    }

    func setEnabled(_ on: Bool) {
        guard !isBusy, canUseEngine, let engine else { return }
        _ = accept(engine.dispatch(.settingsChanged(SettingsPatch(enabled: on)), actuator: screenActuator))
    }

    func setTarget(percent: Int) {
        guard !isBusy, canUseEngine, let engine, (1...100).contains(percent),
              percent != Int((state.settings.targetBrightness * 100).rounded()) else { return }
        _ = accept(engine.dispatch(.settingsChanged(SettingsPatch(targetBrightness: Double(percent) / 100)), actuator: screenActuator))
    }

    func manualRestore() {
        guard !isBusy, canUseEngine, let engine else { return }
        lastError = nil
        testMessage = nil
        recovering = true
        defer { recovering = false; engine.reevaluateReadiness(); refresh() }
        do {
            if try engine.store.testSnapshot() != nil {
                if try engine.restoreBrightnessTest(actuator: screenActuator, manuallyApproved: true) == false {
                    lastError = String(localized: "밝기를 되돌리지 못했어요. 제어 센터에서 원하는 밝기로 맞춰 주세요.")
                }
            } else {
                guard accept(engine.dispatch(.manualRestoreRequested, actuator: screenActuator)) else { return }
                if state.session != nil {
                    lastError = String(localized: "밝기를 되돌리지 못했어요. 아래에서 이전 밝기로 되돌리거나 지금 밝기를 유지해 주세요.")
                }
            }
        } catch {
            markPersistenceFailure(error)
        }
    }

    func keepCurrentBrightness() {
        guard !isBusy, canUseEngine, let engine else { return }
        lastError = nil
        testMessage = nil
        do {
            try engine.dismissBrightnessTest()
            guard accept(engine.dispatch(.recoveryDismissed, actuator: screenActuator)) else { return }
            engine.reevaluateReadiness()
        } catch {
            markPersistenceFailure(error)
        }
    }

    func resetData() {
        guard !isBusy, canUseEngine, let engine else { return }
        do {
            guard try engine.store.testSnapshot() == nil else {
                lastError = String(localized: "먼저 이전 밝기로 되돌리거나 지금 밝기를 유지해 주세요. 그다음 설정을 지울 수 있어요.")
                refresh()
                return
            }
            guard accept(engine.dispatch(.dataResetRequested, actuator: screenActuator)) else { return }
            testMessage = nil
            lastError = state.session == nil ? nil : String(localized: "먼저 이전 밝기로 되돌리거나 지금 밝기를 유지해 주세요. 그다음 설정을 지울 수 있어요.")
        } catch {
            markPersistenceFailure(error)
        }
    }

    /// Explicit, single dim/restore cycle. The UI asks for confirmation before calling this.
    func runBrightnessTest() async {
        guard !isBusy, canUseEngine, let engine, !Task.isCancelled,
              let original = screenActuator.read(), let write = screenActuator.write else { return }
        testRunning = true
        lastError = nil
        testMessage = nil
        defer { testRunning = false; engine.reevaluateReadiness(); refresh() }
        do {
            guard try engine.beginBrightnessTest(observed: original) else { return }
            engine.reevaluateReadiness()
            guard let targetLevel = try engine.store.brightnessTestSnapshot()?.targetLevel else { return }
            let target = Level.fraction(targetLevel)
            // Already-low brightness cannot prove a dim/restore cycle; don't flash or wait in that case.
            guard original - target > 0.01 else {
                _ = try engine.restoreBrightnessTest(actuator: screenActuator)
                lastError = String(localized: "지금 화면이 이미 어두워요. 제어 센터에서 밝기를 조금 올린 뒤 다시 해주세요.")
                return
            }
            write(target)
            let dimVerified = screenActuator.read().map { abs($0 - target) <= 0.01 } ?? false
            refresh()
            try await Task.sleep(for: .seconds(3))
            guard try engine.restoreBrightnessTest(actuator: screenActuator) else {
                lastError = String(localized: "밝기를 되돌리지 못했어요. 아래에서 이전 밝기로 되돌리거나 지금 밝기를 유지해 주세요.")
                return
            }
            if dimVerified {
                engine.recordAutomationRun(Setup.brightnessTest.rawValue)
                testMessage = String(localized: "확인했어요. 원래 밝기로 돌아왔어요.")
            } else {
                lastError = String(localized: "밝기를 낮추지 못했어요. 앱을 열어 둔 상태에서 다시 해주세요.")
            }
        } catch is CancellationError {
            lastError = String(localized: "확인이 중단됐어요. 앱을 열어 둔 상태에서 다시 해주세요.")
            if (try? engine.restoreBrightnessTest(actuator: screenActuator)) != true {
                lastError = String(localized: "밝기를 되돌리지 못했어요. 제어 센터에서 원하는 밝기로 맞춰 주세요.")
            }
        } catch {
            markPersistenceFailure(error)
            if (try? engine.restoreBrightnessTest(actuator: screenActuator)) != true {
                lastError = String(localized: "밝기를 되돌리지 못했어요. 아래에서 이전 밝기로 되돌리거나 지금 밝기를 유지해 주세요.")
            }
        }
    }

    var exportText: String {
        let formatter = ISO8601DateFormatter()
        let lines = diagnostics.map { r in
            "\(formatter.string(from: Date(timeIntervalSince1970: Double(r.wallClockMs) / 1000))) \(r.code) \(r.sessionId ?? "-")"
        }
        return ([String(localized: "ReelDim 진단 기록 (알림 내용·이름·링크는 저장하지 않습니다)"),
                 String(localized: "상태 \(state.label) \(state.readiness.rawValue)"),
                 "currentEnvironment=\((try? AutomationEnvironment.current()) ?? "unavailable")"] + lines)
            .joined(separator: "\n")
    }

    // MARK: - Targets

    var catalog: [CatalogApp] { TargetCatalog.shared }

    @discardableResult
    func setTargets(_ targets: [Target]) -> Bool {
        guard !isBusy, canUseEngine, let engine else { return false }
        let sorted = targets.sorted { $0.id < $1.id }
        guard accept(engine.dispatch(.settingsChanged(SettingsPatch(targets: sorted)), actuator: screenActuator)) else { return false }
        engine.reevaluateReadiness()
        refresh()
        return state.settings.targets == sorted
    }

    @discardableResult
    func addCatalogTargets(_ apps: [CatalogApp], mode: TargetMode = .entry) -> Bool {
        guard !apps.isEmpty, mode != .legacy && mode != .paused else { return false }
        var targets = state.settings.targets
        var known = Set(targets.map(\.id))
        let incoming = Set(apps.map { TargetCatalog.targetId(for: $0) }).subtracting(known)
        guard targets.count + incoming.count <= SettingsValidation.maxTargets else {
            lastError = String(localized: "앱은 최대 20개까지 선택할 수 있어요.")
            return false
        }
        for app in apps {
            let id = TargetCatalog.targetId(for: app)
            guard known.insert(id).inserted else { continue }
            targets.append(mode.applying(to: Target(id: id, label: app.name)))
        }
        return setTargets(targets)
    }

    func setTargetMode(id: String, mode: TargetMode) {
        guard mode != .legacy || id == instagramTargetId else { return }
        updateTarget(id) { $0 = mode.applying(to: $0) }
    }

    func addCustomTarget(id: String, label: String) {
        let trimmedId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedId.isEmpty, !trimmedLabel.isEmpty else { return }
        var targets = state.settings.targets
        guard !targets.contains(where: { $0.id == trimmedId }) else { return }
        targets.append(Target(id: trimmedId, label: trimmedLabel, entry: true))
        setTargets(targets)
    }

    func removeTarget(id: String) {
        setTargets(state.settings.targets.filter { $0.id != id })
    }

    func setTargetEntry(id: String, on: Bool) {
        updateTarget(id) { $0.verifiedWording = false; $0.entry = on }
    }

    func setTargetNotification(id: String, on: Bool) {
        updateTarget(id) { $0.verifiedWording = false; $0.notification = on }
    }

    func setTargetVerified(id: String, on: Bool) {
        updateTarget(id) { target in
            guard id == instagramTargetId else { return }
            target.entry = false
            target.notification = false
            target.verifiedWording = on
        }
    }

    func setBannerVisible(ms: Int) {
        guard !isBusy, canUseEngine, let engine, (1_000...8_000).contains(ms) else { return }
        _ = accept(engine.dispatch(.settingsChanged(SettingsPatch(bannerVisibleMs: Double(ms))), actuator: screenActuator))
    }

    func evidence(_ target: Target, _ kind: String) -> Bool {
        runs["T:\(target.id):\(kind)"] != nil
    }

    private func updateTarget(_ id: String, _ change: (inout Target) -> Void) {
        var targets = state.settings.targets
        guard let index = targets.firstIndex(where: { $0.id == id }) else { return }
        change(&targets[index])
        setTargets(targets)
    }

}

/// UIScreen applies changes asynchronously. Set once, then allow the readback to settle.
@MainActor
enum ScreenBrightness {
    static var screen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })?.screen
    }

    static func read() -> Double? { screen.map { Double($0.brightness) } }

    static func set(_ value: Double, settleWithin seconds: TimeInterval = 1.5) {
        guard let screen else { return }
        screen.brightness = CGFloat(value)
        let deadline = ContinuousClock.now + .seconds(seconds)
        while abs(Double(screen.brightness) - value) > 0.005, ContinuousClock.now < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
    }

    nonisolated static var actuator: Actuator {
        Actuator(read: { MainActor.assumeIsolated { read() } },
                 write: { value in MainActor.assumeIsolated { set(value) } })
    }
}
