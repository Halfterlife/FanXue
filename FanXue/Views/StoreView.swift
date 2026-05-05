import SwiftUI
import StoreKit

struct StoreView: View {
    @StateObject var store = StoreManager.shared
    @Environment(\.dismiss) var dismiss
    
    // 状态：当前选择的订阅周期 (0: 月度, 1: 季度, 2: 年度)
    @State private var subscriptionPeriod = 0
    
    let columns = [GridItem(.flexible()), GridItem(.flexible())]
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 25) {
                        // 1. VIP 订阅区
                        vipSection
                        
                        Divider()
                        
                        // 2. 书币充值区
                        coinSection
                        
                        subscriptionFooterInfo
                        .padding(.horizontal)
                        .padding(.bottom, 30)
                        Color.clear.frame(height: 50)
                    }
                    .padding(.top)
                }
                
                // 3. 加载遮罩
                if store.purchasing {
                    loadingOverlay
                }
            }
            .navigationTitle("福利商城")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                                    Button("恢复购买") {
                                        Task {
                                            await store.restorePurchases()
                                        }
                                    }
                                    .font(.system(size: 15))
                                    // 苹果审核建议恢复购买按钮不要做得像个主要的支付按钮一样显眼，纯文本按钮最合适
                                }
                                
                                // 原有的右侧完成按钮
                                ToolbarItem(placement: .navigationBarTrailing) {
                                    Button("完成") { dismiss() }
                                }
                            }
            .overlay(alignment: .bottom) {
                if !store.transactionMsg.isEmpty {
                    toastMessage
                }
            }
        }
    }
}

// MARK: - 子视图组件扩展
extension StoreView {
    
    // VIP 区域：改为计算属性，减少传参
    private var vipSection: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("尊享会员")
                .font(.title2).bold()
                .padding(.horizontal)
            
            Picker("周期", selection: $subscriptionPeriod) {
                Text("月度").tag(0)
                Text("季度").tag(1)
                Text("年度").tag(2)
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding(.horizontal)
            
            VStack(spacing: 12) {
                vipCard(level: "gold", name: "黄金会员", color: .orange, discount: "9折")
                vipCard(level: "platinum", name: "铂金会员", color: .blue.opacity(0.8), discount: "75折")
                vipCard(level: "diamond", name: "钻石会员", color: .purple, discount: "55折")
            }
            .padding(.horizontal)
        }
    }
    
    // 书币区域：修正了报错位置
    private var coinSection: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("书币充值")
                    .font(.title2).bold()
                Spacer()
                Text("余额: \(store.balance) 币")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal)
            
            LazyVGrid(columns: columns, spacing: 15) {
                ForEach(getSortedCoins()) { product in
                    coinCard(product: product)
                }
            }
            .padding(.horizontal)
        }
    }
    
    private var subscriptionFooterInfo: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text("关于连续订阅与服务声明：")
                    .font(.caption).bold()
                    .foregroundColor(.secondary)
                
                Text("""
                1. 服务名称：连续包月/包季/包年 VIP。
                2. 扣款：苹果 iTunes 账户会在到期前 24 小时内扣费，扣费成功后订阅周期顺延一个订阅周期。
                3. 取消订阅：如需取消订阅，请手动打开苹果手机“设置” -> 进入“Apple ID” -> 点击“订阅”，选择取消当前订阅即可。如未在订阅期结束的至少 24 小时前关闭订阅，此订阅将会自动续订。
                """)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineSpacing(4)
                
                // 协议链接
                HStack(spacing: 4) {
                                Link("自动续费服务协议", destination: URL(string: "https://halfterlife.github.io/brightworld-entertainment/terms.html")!)
                                    .foregroundColor(.blue)
                                Text("|").foregroundColor(.gray)
                                Link("用户服务协议", destination: URL(string: "https://halfterlife.github.io/brightworld-entertainment/terms.html")!)
                                    .foregroundColor(.blue)
                                Text("|").foregroundColor(.gray)
                                Link("隐私政策", destination: URL(string: "https://halfterlife.github.io/brightworld-entertainment/privacy.html")!)
                                    .foregroundColor(.blue)
                            }
                    .font(.caption2)
                    .tint(.blue)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

    // VIP 单个卡片组件
    @ViewBuilder
    private func vipCard(level: String, name: String, color: Color, discount: String) -> some View {
        let suffix = subscriptionPeriod == 0 ? "1m" : (subscriptionPeriod == 1 ? "3m" : "1y")
        let productId = "subscription.\(level).\(suffix)"
        let product = store.products.first(where: { $0.id == productId })
        
        let bonusText = suffix == "1m" ? "赠10-100币" : (suffix == "3m" ? "赠35-350币" : "赠150-1500币")
        
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(name).font(.headline)
                    Text(discount).font(.caption2).bold().padding(4).background(color).foregroundColor(.white).cornerRadius(4)
                }
                Text("全场折扣 · 免广告 · \(bonusText)").font(.caption2).foregroundColor(.secondary)
            }
            
            Spacer()
            
            if let p = product {
                Button(action: { Task { await store.purchase(p) } }) {
                    VStack(spacing: 0) {
                        Text(p.displayPrice).font(.system(size: 16, weight: .bold))
                        Text(subscriptionPeriod == 0 ? "/月" : (subscriptionPeriod == 1 ? "/季" : "/年")).font(.system(size: 10))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(color)
                    .foregroundColor(.white)
                    .cornerRadius(18)
                }
            } else {
                ProgressView().scaleEffect(0.8)
            }
        }
        .padding()
        .background(color.opacity(0.1))
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(color.opacity(0.2), lineWidth: 1))
    }

    // 书币单个卡片组件
    @ViewBuilder
    private func coinCard(product: Product) -> some View {
        Button(action: { Task { await store.purchase(product) } }) {
            VStack(spacing: 8) {
                Text(product.displayName).font(.headline).foregroundColor(.primary)
                
                // 赠币逻辑
                if product.id == "token.21" { Text("+赠1币").font(.caption2).foregroundColor(.red) }
                else if product.id == "token.53" { Text("+赠3币").font(.caption2).foregroundColor(.red) }
                else if product.id == "token.105" { Text("+赠5币").font(.caption2).foregroundColor(.red) }
                else { Text(" ").font(.caption2) }
                
                Text(product.displayPrice)
                    .font(.subheadline).bold()
                    .foregroundColor(.blue)
                    .padding(.horizontal, 12).padding(.vertical, 4)
                    .background(Color.blue.opacity(0.1)).cornerRadius(8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }

    // 加载中遮罩
    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.2).ignoresSafeArea()
            VStack(spacing: 15) {
                ProgressView()
                Text("正在准备支付...").font(.subheadline)
            }
            .padding(25)
            .background(Color(uiColor: .systemBackground))
            .cornerRadius(15)
            .shadow(radius: 10)
        }
    }
    
    // 提示信息
    private var toastMessage: some View {
        Text(store.transactionMsg)
            .font(.caption)
            .padding()
            .background(Material.ultraThinMaterial)
            .cornerRadius(10)
            .padding(.bottom, 20)
    }

    // 辅助函数：排序书币
        private func getSortedCoins() -> [Product] {
            store.products
                .filter { $0.id.contains("token") }
                .sorted { $0.price < $1.price }
        }
}
