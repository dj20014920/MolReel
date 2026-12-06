import Observation
import ReelDimCore
import ReelDimEngine
import UIKit
import WidgetKit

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
    /// Paid state and Pro settings. The shortcuts read the same file, so this is only the screen's copy.
    private(set) var pro = ProFile.load()
    private(set) var rules = AppRulesFile.load()
    private var proClockMs: Int = ProFile.now
    /// Non-nil shows the paywall. Set wherever a free user reaches for something Pro.
    var paywall: PaywallContext?
    var hasPro: Bool { pro.hasPro(at: proClockMs) }
    var trialDaysLeft: Int? { pro.trialDaysLeft(at: proClockMs) }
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
        reloadPro()
    }

    // MARK: - Pro

    /// The shortcuts and the store write the file behind the screen's back; pick their changes up.
    func reloadPro() {
        let now = ProFile.now
        let saved = ProFile.load()
        let stateChanged = pro != saved
        if stateChanged { pro = saved }
        if stateChanged || saved.hasPro(at: now) != pro.hasPro(at: proClockMs) || saved.trialDaysLeft(at: now) != pro.trialDaysLeft(at: proClockMs) {
            proClockMs = now
        }
        reloadRules()
    }

    /// Picks up per-app rules, keywords, and candidates written outside the app process.
    func reloadRules() {
        AppRulesFile.migrateLegacyAwayOnly(settings: state.settings, nowMs: ProFile.now)
        let savedPro = ProFile.load()
        if pro != savedPro { pro = savedPro }
        let saved = AppRulesFile.load()
        if rules != saved { rules = saved }
    }

    func updatePro(_ change: (inout ProState) -> Void) {
        ProFile.update(change)
        reloadPro()
        reloadWidgets()
    }

    /// Needs Pro: another app has the free place, or this app uses a Pro-only mode.
    func isLocked(_ target: Target) -> Bool {
        pro.gated(state.settings, targetId: target.id, proOnlyIds: rules.proOnlyTargetIds, at: ProFile.now)
    }

    /// A free user may add or switch on an app only while no other app is using the free place.
    func freePlaceTaken(by id: String? = nil) -> Bool {
        guard !hasPro, let free = pro.freeTarget(in: state.settings, excluding: rules.proOnlyTargetIds) else { return false }
        return free != id
    }

    /// Free users keep one app: make it this one.
    func chooseFreeTarget(id: String) {
        guard !mode(for: id).requiresPro else { return }
        updatePro { $0.freeTargetId = id }
        setTargetOn(id: id, on: true)
    }

    /// Pro settings sit behind the paywall; switching one off is always allowed.
    func setProSetting(_ on: Bool, _ change: (inout ProState) -> Void) {
        guard hasPro || !on else { paywall = PaywallContext(); return }
        updatePro(change)
    }

    func retryEngine() {
        guard !isBusy else { return }
        do {
            if engine == nil { engine = try engineLoader() }
            guard let engine else { return }
            try loadSavedState(from: engine)
            persistenceError = nil
            lastError = nil
            reloadWidgets()
        } catch {
            markPersistenceFailure(error)
        }
        screenBrightness = screenActuator.read().flatMap { $0.isFinite && (0...1).contains($0) ? $0 : nil }
    }

    private func reloadWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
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
            case .keychainUnlockRequired, .keychainUnavailable:
                message = String(localized: "기기 정보를 읽을 수 없어요. iPhone 잠금을 풀고 다시 시도해 주세요.")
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
        String(localized: "기록을 열지 못해 밝기를 바꾸지 않았어요. 잠금을 풀고 다시 시도해 주세요.")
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
        reloadWidgets()
        return true
    }

    /// Opening ReelDim only cleans up a missed exit or interrupted test; it never starts a preview.
    func becameActive() {
        guard !isBusy, canUseEngine, let engine else { return }
        recovering = true
        defer { recovering = false; refresh(); reloadWidgets() }
        do {
            try retireReels(engine)
            try retireNotifications(engine)
            // Keep only the one-time recovery of a pre-upgrade brightness write.
            let pendingTest = try engine.store.testSnapshot() != nil
            guard engine.currentState().session != nil || pendingTest else { return }
            if pendingTest {
                try resolveInterruptedTest(engine)
            }
            // The engine settles an unconfirmed session on this read (Engine.recoveryResolution).
            guard accept(engine.dispatch(.otherAppForegroundConfirmed, actuator: screenActuator, foregroundTargetAtStart: noTarget)) else { return }
            if state.session?.state == .recoveryRequired {
                // That event itself found the write unconfirmed. MolReel is in front, so this reading is fresh: settle it
                // now, restoring in-app while the screen is still dim. Dismissing instead dropped the saved level with
                // the screen left at 15% (iPhone 12 Pro, 2026-10-30).
                guard accept(engine.dispatch(.timeAdvanced, actuator: screenActuator)) else { return }
            }
            engine.reevaluateReadiness()
        } catch {
            markPersistenceFailure(error)
        }
    }

    /// Reels was folded into "when opened": tapping any Instagram notification opens Instagram, which dims anyway.
    /// A saved Reels switch becomes that, so Instagram runs the same open/leave shortcuts as every other app.
    private func retireReels(_ engine: Engine) throws {
        let targets = engine.currentState().settings.targets
        guard targets.contains(where: \.verifiedWording) else { return }
        // "When opened" now means the app has its own shortcut, which only the add flow creates.
        // An untouched preset row would claim that without one, so it leaves the list.
        let moved = targets.filter { !$0.verifiedWording || $0.entry || $0.notification }.map { target in
            var target = target
            target.verifiedWording = false
            return target
        }
        guard accept(engine.dispatch(.settingsChanged(SettingsPatch(targets: moved)), actuator: screenActuator)) else {
            throw EngineInitializationError.savedStateUnavailable
        }
    }

    /// Dimming on a notification banner is gone: tapping the banner opens the app, whose own shortcut dims it.
    /// A row that only dimmed on notifications has no shortcut and leaves the list; a row switched off stays.
    private func retireNotifications(_ engine: Engine) throws {
        let targets = engine.currentState().settings.targets
        guard targets.contains(where: \.notification) else { return }
        let kept = targets.filter { $0.entry || !$0.notification }.map { target in
            var target = target
            target.notification = false
            return target
        }
        guard accept(engine.dispatch(.settingsChanged(SettingsPatch(targets: kept)), actuator: screenActuator)) else {
            throw EngineInitializationError.savedStateUnavailable
        }
    }

    /// A brightness check that did not finish is settled without asking: still at the check's dim level → put the
    /// saved level back; anything else (already back, or the user's own slider) → keep it.
    private func resolveInterruptedTest(_ engine: Engine) throws {
        if try engine.restoreBrightnessTest(actuator: screenActuator) {
            lastError = nil
            testMessage = String(localized: "이전 밝기로 돌아왔어요.")
            return
        }
        let stillDim = try engine.store.brightnessTestSnapshot()?.targetLevel.map { target in
            Level.reading(screenActuator.read()).map { abs($0.level - target) <= Levels.tolerance(.ios) } ?? false
        } ?? false
        if stillDim, try engine.restoreBrightnessTest(actuator: screenActuator, manuallyApproved: true) {
            lastError = nil
            testMessage = String(localized: "이전 밝기로 돌아왔어요.")
            return
        }
        try engine.dismissBrightnessTest()
        lastError = stillDim ? String(localized: "되돌리지 못했어요. 제어 센터에서 밝기를 맞춰 주세요.") : nil
    }

    func setEnabled(_ on: Bool) {
        guard !isBusy, canUseEngine, let engine else { return }
        _ = accept(engine.dispatch(.settingsChanged(SettingsPatch(enabled: on)), actuator: screenActuator))
        if !on {
            AppRulesFile.update { $0.clearAllPending() }
            reloadRules()
        }
    }

    func setTarget(percent: Int) {
        guard !isBusy, canUseEngine, let engine, (1...100).contains(percent),
              percent != Int((state.settings.targetBrightness * 100).rounded()) else { return }
        _ = accept(engine.dispatch(.settingsChanged(SettingsPatch(targetBrightness: Double(percent) / 100)), actuator: screenActuator))
    }

    func resetData() {
        guard !isBusy, canUseEngine, let engine else { return }
        do {
            if try engine.store.testSnapshot() != nil {
                try resolveInterruptedTest(engine)
            }
            guard accept(engine.dispatch(.dataResetRequested, actuator: screenActuator)) else { return }
            if state.session == nil {
                guard accept(engine.dispatch(.settingsChanged(SettingsPatch(targets: [])), actuator: screenActuator)) else { return }
                updatePro { $0.freeTargetId = nil }
                AppRulesFile.clear()
                reloadRules()
            }
            testMessage = nil
            lastError = state.session == nil ? nil : String(localized: "되돌리는 중이에요.")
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
        defer { testRunning = false; engine.reevaluateReadiness(); refresh(); reloadWidgets() }
        do {
            guard try engine.beginBrightnessTest(observed: original) else { return }
            engine.reevaluateReadiness()
            guard let targetLevel = try engine.store.brightnessTestSnapshot()?.targetLevel else { return }
            let target = Level.fraction(targetLevel)
            // Already-low brightness cannot prove a dim/restore cycle; don't flash or wait in that case.
            guard original - target > 0.01 else {
                _ = try engine.restoreBrightnessTest(actuator: screenActuator)
                lastError = String(localized: "이미 어두워서 확인할 수 없어요. 밝기를 조금 올려 주세요.")
                return
            }
            write(target)
            let dimVerified = screenActuator.read().map { abs($0 - target) <= 0.01 } ?? false
            refresh()
            try await Task.sleep(for: .seconds(3))
            guard try engine.restoreBrightnessTest(actuator: screenActuator) else {
                try resolveInterruptedTest(engine)
                return
            }
            if dimVerified {
                engine.recordAutomationRun(Setup.brightnessTest.rawValue)
                testMessage = String(localized: "확인했어요.")
            } else {
                lastError = String(localized: "어둡게 하지 못했어요. 앱을 연 채로 다시 해 주세요.")
            }
        } catch is CancellationError {
            lastError = String(localized: "확인이 중단됐어요. 앱을 연 채로 다시 해 주세요.")
            if (try? engine.restoreBrightnessTest(actuator: screenActuator)) != true {
                lastError = String(localized: "되돌리지 못했어요. 제어 센터에서 밝기를 맞춰 주세요.")
            }
        } catch {
            markPersistenceFailure(error)
            if (try? engine.restoreBrightnessTest(actuator: screenActuator)) != true {
                lastError = String(localized: "되돌리지 못했어요. 제어 센터에서 밝기를 맞춰 주세요.")
            }
        }
    }

    var exportText: String {
        let formatter = ISO8601DateFormatter()
        let lines = diagnostics.map { r in
            "\(formatter.string(from: Date(timeIntervalSince1970: Double(r.wallClockMs) / 1000))) \(r.code) \(r.sessionId ?? "-")"
        }
        return ([String(localized: "MolReel 진단 기록 (알림 내용·이름·링크는 저장하지 않습니다)"),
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
    func addCatalogTargets(_ apps: [CatalogApp], triggers: TargetTriggers) -> Bool {
        guard !apps.isEmpty, !triggers.isEmpty else { return false }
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
            let target = triggers.applying(to: Target(id: id, label: app.name))
            // An app left with nothing on would silently never dim.
            guard TargetTriggers(target) != TargetTriggers() else { return false }
            targets.append(target)
        }
        guard !isBusy, canUseEngine, let engine else { return false }
        do {
            for id in incoming { try engine.forgetAutomationRuns(targetId: id) }
        } catch {
            markPersistenceFailure(error)
            return false
        }
        return setTargets(targets)
    }

    /// Set by an app row's menu to reopen that app's setup steps.
    var launcherGuide: LauncherDraft?
    /// Set by an app row's menu to edit its dimming mode or keywords.
    var editingMode: ModeEditDraft?

    /// The one-app flow stores the optional file name in `label`; it is display-only.
    @discardableResult
    func addLauncherTarget(_ app: CatalogApp, name: String, mode: AppMode = .open, keywords: [String] = []) -> Bool {
        guard !isBusy, canUseEngine else { return false }
        let id = TargetCatalog.targetId(for: app)
        if mode.requiresPro && !hasPro {
            paywall = PaywallContext()
            return false
        }
        // Every way into the picker ends here (Home, the app list, the widget's plus button).
        if !mode.requiresPro {
            guard !freePlaceTaken(by: id) else { paywall = PaywallContext(); return false }
        }
        let label = AutomationTemplate.launcherName(name, fallback: app.displayName())
        // A shortcut made again starts unconfirmed: "Replace" in Shortcuts switches its automation off.
        forgetLauncherConnection(targetId: id)
        forgetNotifyConnection(targetId: id)
        var targets = state.settings.targets
        if let index = targets.firstIndex(where: { $0.id == id }) {
            targets[index].label = label
            targets[index].entry = true
        } else {
            guard targets.count < SettingsValidation.maxTargets else {
                lastError = String(localized: "앱은 최대 20개까지 선택할 수 있어요.")
                return false
            }
            targets.append(Target(id: id, label: label, entry: true))
        }
        guard setTargets(targets) else { return false }
        setAppRule(targetId: id, mode: mode, keywords: keywords)
        return true
    }

    /// The per-app switch: only `entry` changes, the row and its shortcut stay.
    func setTargetOn(id: String, on: Bool) {
        // Read the saved list, not the on-screen copy: the widget may have changed another app meanwhile.
        var targets = engine?.currentState().settings.targets ?? state.settings.targets
        guard let index = targets.firstIndex(where: { $0.id == id }), targets[index].entry != on else { return }
        targets[index].entry = on
        if !on {
            // Same as the widget's switch, so an old notification-only flag cannot remove the row later.
            targets[index].notification = false
            targets[index].verifiedWording = false
            AppRulesFile.update { $0.clearPending(targetId: id) }
            reloadRules()
        }
        setTargets(targets)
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
        forgetLauncherConnection(targetId: id)
        forgetNotifyConnection(targetId: id)
        if pro.freeTargetId == id {
            updatePro { $0.freeTargetId = nil }
        }
        AppRulesFile.update { $0.removeTarget(id) }
        reloadRules()
        setTargets(state.settings.targets.filter { $0.id != id })
    }

    /// True once the app's own shortcut has reached MolReel. Rows set up before shortcuts per app existed
    /// (one global automation, or an app's entry/exit pair) count as connected through their own evidence,
    /// so a working setup is never shown as unconfirmed.
    func launcherConnected(_ target: Target) -> Bool {
        runs[LauncherConnection.key(target.id)] != nil
            || runs[Setup.globalEntry] != nil
            || Setup.isSatisfied("T:\(target.id):APP", runs: runs)
    }

    /// True once the app's own shortcut has reached MolReel, but only via a legacy pre-unified shortcut
    /// that does not contain the notification trigger needed for keyword mode.
    func hasLegacyOnlyLauncher(_ target: Target) -> Bool {
        launcherConnected(target)
            && runs[UnifiedLauncherConnection.key(target.id)] == nil
            && !notifyConnected(target)
    }

    /// Drops the proof for one app so its row asks for a first tap again.
    func forgetLauncherConnection(targetId: String) {
        guard let engine else { return }
        try? engine.store.forgetAutomationRuns([LauncherConnection.key(targetId), UnifiedLauncherConnection.key(targetId)])
        refresh()
    }

    func mode(for targetId: String) -> AppMode {
        rules.mode(for: targetId)
    }

    func keywords(for targetId: String) -> [String] {
        rules.keywords(for: targetId)
    }

    func setAppRule(targetId: String, mode: AppMode, keywords: [String]) {
        if mode.requiresPro && !hasPro {
            paywall = PaywallContext()
            return
        }
        if mode.requiresPro && pro.freeTargetId == targetId {
            updatePro { if $0.freeTargetId == targetId { $0.freeTargetId = nil } }
        }
        AppRulesFile.update { rules in
            if rules.mode(for: targetId) != mode {
                rules.setMode(targetId: targetId, mode: mode)
            }
            if mode == .keyword {
                rules.setKeywords(targetId: targetId, keywords: keywords)
            }
        }
        reloadRules()
        reloadWidgets()
    }

    func notifyConnected(_ target: Target) -> Bool {
        runs[NotifyConnection.key(target.id)] != nil
    }

    func forgetNotifyConnection(targetId: String) {
        guard let engine else { return }
        try? engine.store.forgetAutomationRuns([NotifyConnection.key(targetId)])
        refresh()
    }

    func setBannerVisible(ms: Int) {
        guard !isBusy, canUseEngine, let engine, (1_000...8_000).contains(ms) else { return }
        _ = accept(engine.dispatch(.settingsChanged(SettingsPatch(bannerVisibleMs: Double(ms))), actuator: screenActuator))
    }

    func evidence(_ target: Target, _ kind: String) -> Bool {
        runs["T:\(target.id):\(kind)"] != nil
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
