import SwiftUI

@main
struct ReelDimApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                HomeView()
                    #if DEBUG
                    .navigationDestination(isPresented: .constant(DebugScreen.requested != nil)) {
                        switch DebugScreen.requested {
                        case "history": HistoryView()
                        default: SetupView()
                        }
                    }
                    #endif
            }
            .environment(model)
            .tint(.lamp)
            #if DEBUG
            .preferredColorScheme(DebugScreen.colorScheme)
            #endif
            .onChange(of: phase, initial: true) { _, now in
                if now == .active { model.becameActive() }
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
