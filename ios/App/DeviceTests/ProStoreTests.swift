import ReelDimCore
import StoreKitTest
import XCTest
@testable import ReelDim

/// The App Store side of Pro against Xcode's local StoreKit test store: no network, no real account.
@MainActor
final class ProStoreTests: XCTestCase {
    /// One session for the whole class: a second session in the same process stops returning products.
    private static var session: SKTestSession!
    private var session: SKTestSession { Self.session }
    private var file: URL!

    override func setUp() async throws {
        try await super.setUp()
        if Self.session == nil {
            Self.session = try SKTestSession(configurationFileNamed: "Pro")
            Self.session.disableDialogs = true
        }
        session.clearTransactions()
        file = FileManager.default.temporaryDirectory.appendingPathComponent("pro-\(UUID().uuidString).json")
        ProFile.testURL = file
    }

    override func tearDown() async throws {
        session.clearTransactions()
        ProFile.testURL = nil
        try? FileManager.default.removeItem(at: file)
        try await super.tearDown()
    }

    /// The test store publishes a purchase to the entitlement list a moment later; refresh until it shows.
    private func refreshed(_ store: ProStore, until done: (ProState) -> Bool) async throws -> ProState {
        for _ in 0..<50 {
            await store.refresh()
            let pro = ProFile.load()
            if done(pro) { return pro }
            try await Task.sleep(for: .milliseconds(200))
        }
        return ProFile.load()
    }

    func testBothProductsLoadAndNothingIsOwnedAtFirst() async throws {
        let store = ProStore()
        await store.loadProducts()
        XCTAssertEqual(store.lifetime?.id, ProStore.lifetimeId)
        XCTAssertEqual(store.lifetime?.displayPrice, "₩2,900")
        XCTAssertEqual(store.trial?.id, ProStore.trialId)
        XCTAssertEqual(store.trial?.price, 0)
        await store.refresh()
        XCTAssertFalse(ProFile.load().hasPro(at: ProFile.now))
        XCTAssertFalse(ProFile.load().trialUsed)
    }

    func testTrialStartsFromItsPurchaseDateAndEndsAfterSevenDays() async throws {
        try await session.buyProduct(identifier: ProStore.trialId)
        let pro = try await refreshed(ProStore()) { $0.trialUsed }
        let now = ProFile.now
        XCTAssertTrue(pro.trialUsed)
        XCTAssertTrue(pro.hasPro(at: now))
        XCTAssertEqual(pro.trialDaysLeft(at: now), 7)
        XCTAssertFalse(pro.hasPro(at: now + ProState.trialMs + 1))
        XCTAssertFalse(pro.owned)
    }

    /// Reinstalling wipes the file; the trial comes back from the store with its first date, not a new one.
    func testAWipedFileGetsTheSameTrialStartBack() async throws {
        let store = ProStore()
        try await session.buyProduct(identifier: ProStore.trialId)
        let started = try await refreshed(store) { $0.trialUsed }
        let first = try XCTUnwrap(started.trialStartedAt)
        try FileManager.default.removeItem(at: file)
        XCTAssertFalse(ProFile.load().trialUsed)
        try await Task.sleep(for: .seconds(1.2))
        await store.refresh()
        XCTAssertEqual(ProFile.load().trialStartedAt, first)
    }

    func testLifetimePurchaseOwnsProAndARefundTakesItBack() async throws {
        let store = ProStore()
        let transaction = try await session.buyProduct(identifier: ProStore.lifetimeId)
        let bought = try await refreshed(store) { $0.owned }
        XCTAssertTrue(bought.owned)
        try session.refundTransaction(identifier: UInt(transaction.id))
        let refunded = try await refreshed(store) { !$0.owned }
        XCTAssertFalse(refunded.owned)
    }

    /// Home-mode settings are the user's; a store refresh must not reset them.
    func testRefreshKeepsHomeModeSettings() async throws {
        ProFile.update { $0.awayOnly = true; $0.muteOnLeave = true; $0.place = .away; $0.savedVolume = 0.4 }
        try await session.buyProduct(identifier: ProStore.lifetimeId)
        let pro = try await refreshed(ProStore()) { $0.owned }
        XCTAssertTrue(pro.owned && pro.awayOnly && pro.muteOnLeave)
        XCTAssertEqual(pro.place, .away)
        XCTAssertEqual(pro.savedVolume, 0.4)
    }
}
