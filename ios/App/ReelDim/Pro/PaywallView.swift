import ReelDimCore
import StoreKit
import SwiftUI

/// Why the paywall opened. An app the user tried to switch on can still be picked as the one free app.
struct PaywallContext: Identifiable {
    var targetId: String?
    var id: String { targetId ?? "pro" }
}

struct PaywallView: View {
    @Environment(AppModel.self) private var model
    @Environment(ProStore.self) private var store
    @Environment(\.purchase) private var purchase
    @Environment(\.dismiss) private var dismiss
    let context: PaywallContext

    var body: some View {
        @Bindable var store = store
        let price = store.lifetime?.displayPrice
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MolReel Pro").font(.largeTitle.bold())
                        Text(String(localized: "한 번 결제하면 계속 써요. 구독이 아니에요."))
                            .foregroundStyle(Color.readableSecondary)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        benefit("square.grid.2x2", String(localized: "앱 20개까지 어둡게"),
                                String(localized: "무료는 앱 1개만 어두워져요."))
                        benefit("bell.badge", String(localized: "특정 친구 알림만 어둡게"),
                                String(localized: "적어 둔 이름이나 아이디가 든 알림을 받았을 때만 어두워져요."))
                        benefit("house", String(localized: "밖에서만 화면 어둡게"),
                                String(localized: "집에서는 고른 앱을 열어도 어두워지지 않아요."))
                        benefit("bell.slash", String(localized: "외출할 때 알아서 조용히"),
                                String(localized: "소리 끄기, 무음, 방해금지 중에 골라요. 집에 오면 원래대로예요."))
                    }
                    VStack(spacing: 10) {
                        if model.pro.owned {
                            // Bought a moment ago (or elsewhere): nothing left to sell on this screen.
                            Label(String(localized: "Pro를 쓰고 있어요"), systemImage: "checkmark.circle.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .accessibilityIdentifier("paywall.owned")
                        } else if !model.pro.trialUsed, let trial = store.trial {
                            MetalActionButton(title: String(localized: "7일 무료로 써 보기"), identifier: "paywall.trial") {
                                buy(trial)
                            }
                        }
                        if model.pro.owned {
                            EmptyView()
                        } else if let lifetime = store.lifetime, let price {
                            MetalActionButton(title: String(localized: "\(price)에 평생 쓰기"), identifier: "paywall.buy") {
                                buy(lifetime)
                            }
                        } else if store.loaded {
                            Text(String(localized: "지금은 결제 정보를 불러올 수 없어요. 인터넷 연결을 확인해 주세요."))
                                .font(.footnote).foregroundStyle(Color.readableSecondary)
                            Button(String(localized: "다시 시도")) { Task { await store.loadProducts() } }
                                .frame(minHeight: 44)
                        } else {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 54)
                        }
                    }
                    .disabled(store.busy)
                    // App Review 3.1.1: say the length, what stops afterwards and what it then costs, before the trial starts.
                    if !model.pro.trialUsed, store.trial != nil, let price {
                        Text(String(localized: "무료 체험은 7일이에요. 끝나면 앱 1개만 계속 어두워지고 키워드 알림과 외출 모드는 멈춰요. 자동으로 결제되지 않아요. 계속 쓰려면 \(price)을 한 번 결제하면 돼요."))
                            .font(.footnote).foregroundStyle(Color.readableSecondary)
                            .accessibilityIdentifier("paywall.terms")
                    }
                    if let targetId = context.targetId, !model.mode(for: targetId).requiresPro {
                        Button(String(localized: "무료로 이 앱 하나만 어둡게 하기")) {
                            model.chooseFreeTarget(id: targetId)
                            dismiss()
                        }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("paywall.free")
                    }
                    Button(String(localized: "구매 복원")) { Task { await store.restore() } }
                        .frame(minHeight: 44)
                        .disabled(store.busy)
                        .accessibilityIdentifier("paywall.restore")
                    if let privacyURL = URL(string: "https://molreel.pages.dev/#privacy") {
                        Link(String(localized: "개인정보 처리방침"), destination: privacyURL)
                            .font(.footnote)
                            .foregroundStyle(Color.readableSecondary)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("paywall.privacy")
                    }
                }
                .padding(20)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(String(localized: "닫기")) { dismiss() }.accessibilityIdentifier("paywall.close")
                }
            }
            .alert(store.message ?? "", isPresented: Binding(
                get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
                Button(String(localized: "닫기"), role: .cancel) {}
            }
            .onChange(of: model.hasPro) { _, hasPro in if hasPro { dismiss() } }
            // Buying during the trial does not change `hasPro` (already true), so watch the purchase itself too.
            .onChange(of: model.pro.owned) { _, owned in if owned { dismiss() } }
        }
    }

    private func benefit(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.lamp).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(Color.readableSecondary)
            }
        }
    }

    private func buy(_ product: Product) {
        Task {
            await store.run {
                let result: Result<Product.PurchaseResult, Error>
                do { result = .success(try await purchase(product)) } catch { result = .failure(error) }
                await store.finish(result)
            }
        }
    }
}
