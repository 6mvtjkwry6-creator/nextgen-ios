import Foundation
import StoreKit

/// Apple In-App Purchase (StoreKit 2) for Next Gen Learning UK.
/// The website asks for products / purchase / restore / sync through the bridge in ShellView.
/// Signed transactions go back to the page, which sends them to the server to be verified.
final class IAPStore {
    static let ids = [
        "com.nextgenlearninguk.full.monthly",
        "com.nextgenlearninguk.mock.monthly",
        "com.nextgenlearninguk.mock.6months"
    ]

    private var updatesTask: Task<Void, Never>?

    init() {
        // Finish renewals and purchases approved later (Ask to Buy) so the queue never blocks.
        updatesTask = Task.detached {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
            }
        }
    }

    deinit { updatesTask?.cancel() }

    // MARK: Products

    func products() async -> [String: Any] {
        do {
            let items = try await Product.products(for: Self.ids)
            let order = Dictionary(uniqueKeysWithValues: Self.ids.enumerated().map { ($1, $0) })
            let sorted = items.sorted { (order[$0.id] ?? 0) < (order[$1.id] ?? 0) }
            let rows: [[String: Any]] = sorted.map { p in
                ["id": p.id, "title": title(p.id), "price": p.displayPrice, "period": periodText(p)]
            }
            return ["products": rows]
        } catch {
            return ["error": "load_failed"]
        }
    }

    private func title(_ id: String) -> String {
        switch id {
        case "com.nextgenlearninguk.full.monthly": return "Full course, monthly"
        case "com.nextgenlearninguk.mock.monthly": return "Mock Exam Pass, monthly"
        case "com.nextgenlearninguk.mock.6months": return "Mock Exam Pass, 6 months"
        default: return "Subscription"
        }
    }

    private func periodText(_ p: Product) -> String {
        guard let period = p.subscription?.subscriptionPeriod else { return "" }
        let n = period.value
        switch period.unit {
        case .day: return n == 1 ? "Renews every day" : "Renews every \(n) days"
        case .week: return n == 1 ? "Renews every week" : "Renews every \(n) weeks"
        case .month: return n == 1 ? "Renews every month" : "Renews every \(n) months"
        case .year: return n == 1 ? "Renews every year" : "Renews every \(n) years"
        @unknown default: return ""
        }
    }

    // MARK: Purchase

    func purchase(_ id: String, token: String) async -> [String: Any] {
        guard Self.ids.contains(id),
              let product = try? await Product.products(for: [id]).first else {
            return ["status": "error"]
        }
        var options: Set<Product.PurchaseOption> = []
        if let uuid = UUID(uuidString: token) { options.insert(.appAccountToken(uuid)) }
        do {
            let result = try await product.purchase(options: options)
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    return ["status": "success", "jws": verification.jwsRepresentation]
                case .unverified:
                    return ["status": "error"]
                }
            case .pending:
                return ["status": "pending"]
            case .userCancelled:
                return ["status": "cancelled"]
            @unknown default:
                return ["status": "error"]
            }
        } catch {
            return ["status": "error"]
        }
    }

    // MARK: Restore / sync

    func restore() async -> [String: Any] {
        try? await AppStore.sync()
        return await entitlements()
    }

    func entitlements() async -> [String: Any] {
        var list: [String] = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, Self.ids.contains(transaction.productID) {
                list.append(result.jwsRepresentation)
            }
        }
        return ["jws": list]
    }
}
