import ReelDimCore
import StoreKitTest
import SwiftUI
import XCTest
@testable import ReelDim

/// Renders the paywall with the local test store's prices: the picture App Review asks for with each in-app
/// purchase. Run this class on its own (a second test-store session in one process stops returning products).
@MainActor
final class PaywallSnapshotTests: XCTestCase {
    func testRenderPaywallForReview() async throws {
        let session = try SKTestSession(configurationFileNamed: "Pro")
        session.disableDialogs = true
        session.clearTransactions()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("pro-\(UUID().uuidString).json")
        ProFile.testURL = file
        defer {
            session.clearTransactions()
            ProFile.testURL = nil
            try? FileManager.default.removeItem(at: file)
        }

        let store = ProStore()
        await store.loadProducts()
        // The price follows the simulator's storefront (₩2,900 in Korea, $1.99 in the US); either is fine here.
        XCTAssertNotNil(store.lifetime)
        XCTAssertEqual(store.trial?.price, 0)

        let paywall = PaywallView(context: PaywallContext())
            .environment(AppModel())
            .environment(store)
            .tint(.lamp)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: paywall)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(2))

        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "iap-review-paywall"
        attachment.lifetime = .keepAlways
        add(attachment)
        window.isHidden = true
    }
}
