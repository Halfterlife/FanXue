import SwiftUI
import StoreKit

struct StoreConfig {
    static let productIds = [
        "token.5", "token.10", "token.21", "token.53", "token.105", "token.210",
        "subscription.gold.1m", "subscription.gold.3m", "subscription.gold.1y",
        "subscription.platinum.1m", "subscription.platinum.3m", "subscription.platinum.1y",
        "subscription.diamond.1m", "subscription.diamond.3m", "subscription.diamond.1y"
    ]
}

@MainActor
class StoreManager: ObservableObject {
    static let shared = StoreManager()

    @Published var products: [Product] = []
    @Published var purchasing = false
    @Published var transactionMsg = ""
    @Published var balance = 0

    init() {
        Task { await listenForTransactions() }
        Task { await requestProducts() }
    }

    func requestProducts() async {
        do {
            let storeProducts = try await Product.products(for: StoreConfig.productIds)
            products = storeProducts.sorted(by: { $0.price < $1.price })
        } catch {
            print("Failed to load products: \(error)")
        }
    }

    func purchase(_ product: Product) async {
        guard SKPaymentQueue.canMakePayments() else {
            transactionMsg = "In-app purchases are not allowed on this device."
            return
        }

        purchasing = true
        transactionMsg = "Connecting to the App Store..."

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                transactionMsg = "Purchase completed. Verifying..."
                await handleTransaction(verification)
            case .userCancelled:
                transactionMsg = "Purchase cancelled."
            case .pending:
                transactionMsg = "Purchase is pending approval."
            @unknown default:
                transactionMsg = "Unknown purchase result."
            }
        } catch {
            transactionMsg = purchaseErrorMessage(for: error)
            print("StoreKit purchase error: \(error)")
        }

        purchasing = false
    }

    private func handleTransaction(_ verification: VerificationResult<StoreKit.Transaction>) async {
        switch verification {
        case .verified(let transaction):
            let success = await verifyTransactionWithRetries(transaction)

            if success {
                transactionMsg = "Purchase verified."
                await transaction.finish()
            } else {
                transactionMsg = "Receipt sync is delayed. Please try Restore Purchases later."
            }

        case .unverified(_, _):
            transactionMsg = "Apple signature verification failed."
        }
    }

    @MainActor
    private func fetchReceiptData(forceRefresh: Bool) async -> String? {
        if !forceRefresh, let cachedReceipt = readLocalReceiptData() {
            return cachedReceipt
        }

        print("Refreshing app receipt...")
        let refresher = ReceiptRefresher()
        do {
            try await refresher.refresh()
        } catch {
            print("Receipt refresh failed: \(error)")
        }

        return readLocalReceiptData()
    }

    @MainActor
    private func verifyTransactionWithRetries(_ transaction: StoreKit.Transaction) async -> Bool {
        for attempt in 1...4 {
            transactionMsg = "Syncing receipt (\(attempt)/4)..."

            guard let receiptBase64 = await fetchReceiptData(forceRefresh: attempt > 1) else {
                if attempt < 4 {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    continue
                }
                return false
            }

            print("Receipt attempt \(attempt), length: \(receiptBase64.count)")

            let success = await APIService.shared.verifyReceipt(
                receipt: receiptBase64,
                productId: transaction.productID,
                transactionId: String(transaction.id),
                originalTransactionId: String(transaction.originalID)
            )

            if success {
                return true
            }

            if attempt < 4 {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }

        return false
    }

    private func readLocalReceiptData() -> String? {
        guard let appStoreReceiptURL = Bundle.main.appStoreReceiptURL,
              let data = try? Data(contentsOf: appStoreReceiptURL),
              !data.isEmpty else {
            return nil
        }

        return data.base64EncodedString(options: [])
    }

    func listenForTransactions() async {
        for await result in Transaction.updates {
            await handleTransaction(result)
        }
    }

    func restorePurchases() async {
        purchasing = true
        transactionMsg = "Restoring purchases..."

        do {
            try await AppStore.sync()

            guard let receiptBase64 = await fetchReceiptData(forceRefresh: true) else {
                transactionMsg = "No purchase record was found."
                purchasing = false
                return
            }

            let success = await APIService.shared.verifyReceipt(receipt: receiptBase64)

            if success {
                transactionMsg = "Purchases restored."
            } else {
                transactionMsg = "No valid purchase was found for this Apple ID."
            }
        } catch {
            transactionMsg = "Restore failed: \(error.localizedDescription)"
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            self.purchasing = false
        }
    }

    func updateBalance(newBalance: Int) {
        balance = newBalance
    }

    private func purchaseErrorMessage(for error: Error) -> String {
        let nsError = error as NSError
        let debugCode = "[\(nsError.domain) #\(nsError.code)]"

        if nsError.domain == SKErrorDomain,
           let code = SKError.Code(rawValue: nsError.code) {
            switch code {
            case .paymentCancelled:
                return "User cancelled the payment."
            case .paymentNotAllowed:
                return "Payments are not allowed for this Apple ID or device \(debugCode)"
            case .storeProductNotAvailable:
                return "This product is not available in the current storefront \(debugCode)"
            case .cloudServicePermissionDenied:
                return "Payment permission was denied \(debugCode)"
            case .overlayCancelled:
                return "The payment sheet was closed."
            case .overlayTimeout:
                return "The payment request timed out \(debugCode)"
            default:
                return "Payment failed: \(nsError.localizedDescription) \(debugCode)"
            }
        }

        return "Payment failed: \(nsError.localizedDescription) \(debugCode)"
    }
}

class ReceiptRefresher: NSObject, SKRequestDelegate {
    private var continuation: CheckedContinuation<Void, Error>?

    func refresh() async throws {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let request = SKReceiptRefreshRequest()
            request.delegate = self
            request.start()
        }
    }

    func requestDidFinish(_ request: SKRequest) {
        continuation?.resume()
        continuation = nil
    }

    func request(_ request: SKRequest, didFailWithError error: Error) {
        continuation?.resume(throwing: error)
        continuation = nil
    }
}
