import SwiftUI
import StoreKit

struct RechargeView: View {
    @Environment(\.dismiss) var dismiss
    @StateObject var storeManager = StoreManager.shared

    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemGray6).ignoresSafeArea()

                VStack(spacing: 20) {
                    assetHeader

                    if storeManager.products.isEmpty {
                        Spacer()
                        ProgressView("Loading products...")
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(storeManager.products.filter { $0.id.contains("token") }) { product in
                                    productCard(product)
                                }
                            }
                            .padding()
                        }
                    }

                    Text("Recharge means you agree to the purchase terms.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.bottom)
                }

                if storeManager.purchasing {
                    ZStack {
                        Color.black.opacity(0.3).ignoresSafeArea()
                        VStack(spacing: 15) {
                            ProgressView()
                            Text(storeManager.transactionMsg.isEmpty ? "Processing order..." : storeManager.transactionMsg)
                                .font(.subheadline)
                        }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(10)
                    }
                }
            }
            .navigationTitle("Recharge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { dismiss() }
                }
            }
            .task {
                await storeManager.requestProducts()
            }
        }
    }

    private var assetHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("Current balance")
                    .font(.caption)
                    .foregroundColor(.secondary)

                HStack(alignment: .bottom, spacing: 5) {
                    Image(systemName: "dollarsign.circle.fill")
                        .foregroundColor(.orange)
                    Text("\(storeManager.balance)")
                        .font(.title.bold())
                }
            }

            Spacer()
        }
        .padding()
        .background(Color.white)
    }

    private func productCard(_ product: Product) -> some View {
        Button(action: { handlePurchase(product) }) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.displayName)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text(product.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Text(product.displayPrice)
                    .fontWeight(.bold)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.yellow)
                    .foregroundColor(.black)
                    .cornerRadius(20)
            }
            .padding()
            .background(Color.white)
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(storeManager.purchasing)
    }

    private func handlePurchase(_ product: Product) {
        Task {
            await storeManager.purchase(product)

            let message = storeManager.transactionMsg
            if message.contains("成功") || message == "Purchase verified." {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                dismiss()
            }
        }
    }
}
