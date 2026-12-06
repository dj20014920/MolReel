import Foundation
import Observation
import ReelDimCore
import StoreKit
import WidgetKit

/// The App Store side of Pro: two one-time products and nothing else.
/// - `lifetime`: the paid unlock.
/// - `trial`: a free product named "7-day Trial" (App Review Guideline 3.1.1). Its purchase date starts the trial and
///   stays on the Apple account, so deleting and reinstalling the app cannot start a second one.
@MainActor
@Observable
final class ProStore {
    static let lifetimeId = "app.reeldim.ios.pro.lifetime"
    static let trialId = "app.reeldim.ios.pro.trial7"

    private(set) var lifetime: Product?
    private(set) var trial: Product?
    private(set) var busy = false
    private(set) var loaded = false
    var message: String?
    /// Called after the saved Pro state changed.
    var onChange: () -> Void = {}

    private var updates: Task<Void, Never>?
    private var revision = 0

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task { await loadProducts(); await refresh() }
    }

    func loadProducts() async {
        let products = (try? await Product.products(for: [Self.lifetimeId, Self.trialId])) ?? []
        lifetime = products.first { $0.id == Self.lifetimeId }
        trial = products.first { $0.id == Self.trialId }
        loaded = true
    }

    /// The App Store is the only authority: what it lists replaces what the file says.
    func refresh() async {
        let startRevision = revision
        var owned = false
        var trialStartedAt: Int?
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement, transaction.revocationDate == nil,
                  transaction.ownershipType == .purchased else { continue }
            if transaction.productID == Self.lifetimeId { owned = true }
            if transaction.productID == Self.trialId {
                trialStartedAt = Int(transaction.originalPurchaseDate.timeIntervalSince1970 * 1000)
            }
        }
        #if DEBUG
        if ProDebug.override != nil { return }
        #endif
        if revision == startRevision {
            let now = ProFile.now
            ProFile.update { pro in
                pro.owned = owned
                pro.trialStartedAt = trialStartedAt
                _ = pro.see(now)
            }
            WidgetCenter.shared.reloadAllTimelines()
        }
        onChange()
    }

    /// The view runs the purchase (it owns the purchase sheet's scene) and hands the result here.
    func finish(_ result: Result<Product.PurchaseResult, Error>) async {
        switch result {
        case .success(.success(let verification)):
            guard case .verified(let transaction) = verification else {
                message = String(localized: "결제를 마치지 못했어요. 잠시 뒤 다시 해 주세요.")
                break
            }
            // Record this purchase itself: the entitlement list can lag a moment behind a fresh purchase, and
            // re-reading it right now could switch Pro back off. The next refresh confirms it.
            record(transaction)
            await transaction.finish()
        case .success(.pending):
            message = String(localized: "결제 승인을 기다리고 있어요. 승인되면 Pro가 바로 켜져요.")
        case .success(.userCancelled):
            break
        case .success:
            break
        case .failure:
            message = String(localized: "결제를 마치지 못했어요. 잠시 뒤 다시 해 주세요.")
        }
    }

    private func record(_ transaction: Transaction) {
        guard transaction.revocationDate == nil else { return }
        revision += 1
        let now = ProFile.now
        ProFile.update { pro in
            if transaction.productID == Self.lifetimeId { pro.owned = true }
            if transaction.productID == Self.trialId, pro.trialStartedAt == nil {
                pro.trialStartedAt = Int(transaction.originalPurchaseDate.timeIntervalSince1970 * 1000)
            }
            _ = pro.see(now)
        }
        WidgetCenter.shared.reloadAllTimelines()
        onChange()
    }

    func run(_ work: () async -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await work()
    }

    func restore() async {
        await run {
            do { try await AppStore.sync() } catch StoreKitError.userCancelled {
                return  // Closing the sign-in sheet is not a failure, so there is nothing to say.
            } catch {
                message = String(localized: "구매 내역을 불러오지 못했어요. 잠시 뒤 다시 해 주세요.")
                return
            }
            await refresh()
            let pro = ProFile.load()
            message = pro.owned ? String(localized: "구매 내역을 찾았어요. 이제 Pro를 쓸 수 있어요.")
                : pro.hasPro(at: ProFile.now) ? nil
                : String(localized: "이 Apple 계정에는 구매 내역이 없어요.")
        }
    }
}

#if DEBUG
/// UI tests and screenshots only: `REELDIM_UI_TEST_PRO=free|trial|expired|owned` inside the isolated test store.
enum ProDebug {
    static let override: String? = {
        let env = ProcessInfo.processInfo.environment
        guard let namespace = env["REELDIM_UI_TEST_STORE"], UUID(uuidString: namespace) != nil else { return nil }
        return env["REELDIM_UI_TEST_PRO"]
    }()

    static func apply() {
        guard let override else { return }
        let now = ProFile.now
        ProFile.update { pro in
            pro = ProState()
            switch override {
            case "owned": pro.owned = true
            case "trial": pro.trialStartedAt = now - 2 * 86_400_000
            case "expired": pro.trialStartedAt = now - 8 * 86_400_000
            default: break
            }
        }
    }
}
#endif
