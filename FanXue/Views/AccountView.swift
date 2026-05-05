import SwiftUI

struct AccountView: View {
    // --- 状态变量：改为由服务器驱动 ---
    @State private var userBookCoins: Int = 0
    @State private var userBookCoupons: Int = 0
    @State private var isLoading = false
    
    // 用于控制 Tab 切换
    @Binding var mainTabSelection: Int
    @Environment(\.dismiss) var dismiss
    
    // 控制充值弹窗
    @State private var showRechargeSheet = false

    var body: some View {
        List {
            // 1. 资产展示区
            Section(header: Text("资产详情")) {
                HStack {
                    Label("我的书币", systemImage: "bitcoinsign.circle.fill")
                        .foregroundColor(.orange)
                    Spacer()
                    if isLoading {
                        ProgressView()
                    } else {
                        Text("\(userBookCoins)").bold()
                    }
                }
                HStack {
                    Label("我的书券", systemImage: "ticket.fill")
                        .foregroundColor(.red)
                    Spacer()
                    if isLoading {
                        ProgressView()
                    } else {
                        Text("\(userBookCoupons)").bold()
                    }
                }
            }
            
            // 2. 充值按钮区
            Section {
                Button(action: {
                    showRechargeSheet = true
                }) {
                    HStack {
                        Spacer()
                        Image(systemName: "creditcard.fill")
                        Text("立即充值")
                            .fontWeight(.bold)
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .foregroundColor(.white)
                }
                .listRowBackground(Color.orange)
            }
            
            // 3. 获取书券区
            Section(footer: Text("注：书币通过充值获得，书券通过活动领取。")) {
                Button(action: {
                    mainTabSelection = 2 // 跳转到福利中心 Tab
                    dismiss()
                }) {
                    Text("获取书券")
                        .fontWeight(.medium)
                        .foregroundColor(.blue)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        .navigationTitle("我的账户")
        // 添加下拉刷新功能
        .refreshable {
            await fetchBalance()
        }
        .hideTabBar()
        // 页面出现时自动抓取最新余额
        .onAppear {
            Task {
                await fetchBalance()
            }
        }
        // 在 AccountView.swift 中
        .sheet(isPresented: $showRechargeSheet) {
            // 原来是 RechargeView()，改成 StoreView()
            StoreView()
                .onDisappear {
                    Task { await fetchBalance() }
                }
        }
    }
    
    // --- 核心逻辑：从服务器获取最新余额 ---
    private func fetchBalance() async {
        isLoading = true
        do {
            let profile = try await APIService.shared.fetchUserProfile()
            await MainActor.run {
                self.userBookCoins = profile.bookCoins
                self.userBookCoupons = profile.bookCoupons
                self.isLoading = false
            }
        } catch {
            print("刷新余额失败: \(error)")
            isLoading = false
        }
    }
}
