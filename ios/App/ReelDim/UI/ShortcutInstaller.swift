import ReelDimCore
import SwiftUI
import UIKit

/// Import is a system-owned consent flow, not proof that an automation is enabled.
enum AutomationTemplate: Identifiable {
    case restore, entry, notification
    case globalEntry, globalNotification, bannerEnd
    case wpApps, wpNotifications, wpWake
    case target(bundleId: String)

    var id: String {
        switch self {
        case .restore: "ReelDim-C-Restore"
        case .entry: "ReelDim-B-Entry"
        case .notification: "ReelDim-A-Notification"
        case .globalEntry: "ReelDim-A-Apps"
        case .globalNotification: "ReelDim-B-Notifications"
        case .bannerEnd: "ReelDim-C-Banner"
        case .wpApps: "MolReel-WP-Apps"
        case .wpNotifications: "MolReel-WP-Notifications"
        case .wpWake: "MolReel-WP-Wake"
        case .target(let bundleId): "Target-\(bundleId)-Notification"
        }
    }

    func resourceName(language: String) -> String {
        if case .notification = self, !language.hasPrefix("ko") { return id + "-English" }
        return id
    }

    var url: URL? {
        // Old graphs stay in Git for rollback, not in the shipped app or its import flow.
        guard [AutomationTemplate.wpApps, .wpNotifications, .wpWake].contains(where: { $0.id == id }),
              let source = Bundle.main.url(forResource: id, withExtension: "shortcut",
                                          subdirectory: "WhitePointTemplates") else { return nil }
        let fileName: String
        switch self {
        case .restore: fileName = "MolReel - " + String(localized: "앱을 나갈 때")
        case .entry: fileName = "MolReel - " + String(localized: "앱을 열 때")
        case .notification: fileName = "MolReel - " + String(localized: "릴스 알림")
        case .globalEntry: fileName = "MolReel - " + String(localized: "앱을 열고 나갈 때")
        case .globalNotification: fileName = "MolReel - " + String(localized: "알림이 올 때")
        case .bannerEnd: fileName = "MolReel - " + String(localized: "알림이 사라진 뒤")
        case .wpApps: fileName = "MolReel · " + String(localized: "앱을 열고 나갈 때")
        case .wpNotifications: fileName = "MolReel · " + String(localized: "알림이 올 때")
        case .wpWake: fileName = "MolReel · " + String(localized: "알림이 사라진 뒤")
        case .target(let bundleId):
            guard let app = TargetCatalog.shared.first(where: { $0.bundleId == bundleId }) else { return source }
            let title = String(localized: "알림이 올 때")
            fileName = "MolReel - \(app.displayName()) - \(title)".replacingOccurrences(of: "/", with: "-")
        }
        // A friendly import name; signed workflow bytes remain unchanged. No customer document saving.
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AutomationImports", isDirectory: true)
        let destination = directory.appendingPathComponent(fileName).appendingPathExtension("shortcut")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(contentsOf: source).write(to: destination, options: .atomic)
            return destination
        } catch { return nil }
    }
}

struct ShortcutInstaller: UIViewControllerRepresentable {
    let url: URL
    let finished: (String?) -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        DocumentHost(url: url, finished: finished)
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

@MainActor
private final class DocumentHost: UIViewController, @preconcurrency UIDocumentInteractionControllerDelegate {
    private let url: URL
    private let finished: (String?) -> Void
    private var document: UIDocumentInteractionController?
    private var sending = false
    private var completed = false

    init(url: URL, finished: @escaping (String?) -> Void) {
        self.url = url
        self.finished = finished
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard document == nil else { return }
        let controller = UIDocumentInteractionController(url: url)
        controller.delegate = self
        document = controller
        if !controller.presentOpenInMenu(from: view.bounds, in: view, animated: true) {
            complete(String(localized: "단축어를 열지 못했어요. 단축어 앱이 있는지 확인해 주세요."))
        }
    }

    func documentInteractionController(_ controller: UIDocumentInteractionController, willBeginSendingToApplication application: String?) {
        sending = true
    }

    func documentInteractionController(_ controller: UIDocumentInteractionController, didEndSendingToApplication application: String?) {
        complete(nil)
    }

    func documentInteractionControllerDidDismissOpenInMenu(_ controller: UIDocumentInteractionController) {
        if !sending { complete(nil) }
    }

    private func complete(_ message: String?) {
        guard !completed else { return }
        completed = true
        finished(message)
    }
}
