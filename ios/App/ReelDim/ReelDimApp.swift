import SwiftUI

@main
struct ReelDimApp: App {
    @State private var model = AppModel()
    @State private var showWidgetTargets = false
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                HomeView()
                    .navigationDestination(isPresented: $showWidgetTargets) {
                        TargetsView(openPickerOnAppear: true)
                    }
            }
            .onOpenURL { url in
                guard url.scheme == "molreel", url.host == "targets" else { return }
                showWidgetTargets = true
            }
            .environment(model)
            .tint(.lamp)
            // The message itself is the title: errors here range from the 20-app limit to a pending restore.
            .alert(model.lastError ?? "", isPresented: Binding(
                get: { model.canUseEngine && model.lastError != nil },
                set: { if !$0 { model.lastError = nil } })) {
                Button(String(localized: "닫기"), role: .cancel) {}
            }
            #if DEBUG
            .preferredColorScheme(DebugScreen.colorScheme)
            #endif
            .task(id: model.state.settings.targets.map(\.id)) {
                await WidgetIcons.sync(model.state.settings.targets.map(\.id))
            }
            .task(id: phase) {
                guard phase == .active else { return }
                model.becameActive()
                // A Shortcut can finish after we return. Refresh once after
                // activation, then only while a brightness write is pending.
                repeat {
                    do { try await Task.sleep(for: .seconds(1)) }
                    catch { return }
                    guard model.canUseEngine, !Task.isCancelled else { return }
                    model.refresh()
                } while model.state.session?.state == .preparing || model.state.session?.state == .restoring
            }
        }
    }
}

#if DEBUG
/// Screenshot capture only: `simctl launch … -ui-screen setup|history`.
enum DebugScreen {
    static let colorScheme: ColorScheme? = {
        let env = ProcessInfo.processInfo.environment
        guard let namespace = env["REELDIM_UI_TEST_STORE"], UUID(uuidString: namespace) != nil else { return nil }
        return env["REELDIM_UI_TEST_DARK"] == "1" ? .dark : nil
    }()

    static let requested: String? = {
        let args = ProcessInfo.processInfo.arguments
        return args.firstIndex(of: "-ui-screen").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
    }()
}
#endif
