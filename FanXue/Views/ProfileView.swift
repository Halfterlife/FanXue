import SwiftUI

struct ProfileView: View {
    @AppStorage("isLoggedIn") private var isLoggedIn = false
    @Binding var mainTabSelection: Int

    // --- 状态变量 ---
    @State private var username: String = "点击登录账号"
    @State private var userIdDisplay: String = "登录后同步书架和资产"
    @State private var userBookCoins: Int = 0
    @State private var userBookCoupons: Int = 0
    
    @State private var showLoginSheet = false
    @State private var cacheSize: String = "0 MB"
    @State private var showClearAlert = false
    
    @State private var showDeleteAccountAlert = false
    @State private var isDeletingAccount = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // 1. 顶部个人信息
                    headerUserInfoSection
                    
                    // 2. 资产卡片
                    balanceBarDisplay
                    
                    // 3. 记录快捷入口
                    HStack(spacing: 0) {
                        NavigationLink(destination: RecordListView(title: "充值记录")) {
                            gridIconItem(icon: "gift.fill", title: "充值记录", color: .orange)
                        }
                        NavigationLink(destination: RecordListView(title: "消费记录")) {
                            gridIconItem(icon: "doc.text.fill", title: "消费记录", color: .red)
                        }
                    }
                    .padding().background(Color.white).cornerRadius(12).padding(.horizontal)

                    // 4. 功能列表
                    VStack(spacing: 0) {
                        NavigationLink(destination: AccountView(mainTabSelection: $mainTabSelection)) {
                            menuRowItem(icon: "person.crop.square", title: "我的账户", trailingText: "")
                        }
                        Divider().padding(.leading, 50)
                        NavigationLink(destination: FeedbackView()) {
                            menuRowItem(icon: "envelope", title: "意见反馈", trailingText: "")
                        }
                        Divider().padding(.leading, 50)
                        
                        Link(destination: URL(string: "https://halfterlife.github.io/brightworld-entertainment/terms")!) {
                                                    menuRowItem(icon: "doc.text", title: "用户协议", trailingText: "")
                                                }
                                                Divider().padding(.leading, 50)
                                                Link(destination: URL(string: "https://halfterlife.github.io/brightworld-entertainment/privacy")!) {
                                                    menuRowItem(icon: "hand.raised", title: "隐私政策", trailingText: "")
                                                }
                                                Divider().padding(.leading, 50)
                        
                        NavigationLink(destination: BecomeAuthorView()) {
                        menuRowItem(icon: "pencil.line", title: "成为作者", trailingText: "")
                        }
                        Divider().padding(.leading, 50)
                        Button(action: { showClearAlert = true }) {
                            menuRowItem(icon: "trash", title: "清除缓存", trailingText: cacheSize)
                        }
                        if isLoggedIn {
                                                    Divider().padding(.leading, 50)
                                                    Button(action: { showDeleteAccountAlert = true }) {
                                                        HStack {
                                                            Image(systemName: "person.crop.circle.badge.xmark")
                                                                .foregroundColor(.red)
                                                                .frame(width: 24)
                                                            Text("注销账号")
                                                                .font(.system(size: 16))
                                                                .foregroundColor(.red)
                                                            Spacer()
                                                            if isDeletingAccount {
                                                                ProgressView()
                                                            } else {
                                                                Image(systemName: "chevron.right")
                                                                    .font(.system(size: 14))
                                                                    .foregroundColor(.gray)
                                                            }
                                                        }
                                                        .padding()
                                                        .contentShape(Rectangle())
                                                    }
                                                    .disabled(isDeletingAccount)
                                                }
                                            }
                    .background(Color.white).cornerRadius(12).padding(.horizontal)
                    
                    Text("版本 1.0.0").font(.caption2).foregroundColor(.gray.opacity(0.5)).padding(.top, 10)
                }
                .padding(.vertical)
            }
            .background(Color(.systemGray6))
            .navigationBarTitleDisplayMode(.inline)
            .refreshable {
                await refreshDataAsync()
            }
            .onAppear {
                UITabBar.setTabBarHidden(false)
                Task { await refreshDataAsync() }
                CacheManager.instance.getCacheSize { size in
                        self.cacheSize = size
                    }
            }
            .onChange(of: isLoggedIn) { newValue in
                Task { await refreshDataAsync() }
            }
            .sheet(isPresented: $showLoginSheet) {
                LoginView(isPresented: $showLoginSheet)
            }
            .alert("提示", isPresented: $showClearAlert) {
                Button("取消", role: .cancel) { }
                
                Button("确定清理", role: .destructive) {
                    CacheManager.instance.clearCache {
                        // 清理完后更新界面显示为 0 KB
                        CacheManager.instance.getCacheSize { size in
                            self.cacheSize = size
                        }
                        // 可选：加个震动反馈
                        let generator = UINotificationFeedbackGenerator()
                        generator.notificationOccurred(.success)
                    }
                }
            } message: {
                Text("确定要清除应用内的临时文件吗？")
            }
            .alert("注销账号", isPresented: $showDeleteAccountAlert) {
                            Button("取消", role: .cancel) { }
                            Button("确认注销", role: .destructive) {
                                Task {
                                    await performDeleteAccount()
                                }
                            }
                        } message: {
                            Text("账号注销后将无法恢复，您的书币、书券及阅读记录将被永久清除。是否确认继续？")
                        }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    // --- 数据逻辑处理 ---

    private func refreshDataAsync() async {
        if isLoggedIn {
            do {
                let profile = try await APIService.shared.fetchUserProfile()
                await MainActor.run {
                    self.username = profile.username
                    self.userIdDisplay = "ID: \(profile.userId)"
                    self.userBookCoins = profile.bookCoins
                    self.userBookCoupons = profile.bookCoupons
                }
            } catch {
                print("同步个人信息失败: \(error)")
            }
        } else {
            await MainActor.run {
                self.username = "点击登录账号"
                self.userIdDisplay = "登录后同步书架和资产"
                self.userBookCoins = 0
                self.userBookCoupons = 0
            }
        }
    }

    private func logoutAction() {
        UserDefaults.standard.removeObject(forKey: "user_token")
        isLoggedIn = false
    }
    
    private func performDeleteAccount() async {
            isDeletingAccount = true
            do {
                let success = try await APIService.shared.deleteAccount()
                await MainActor.run {
                    isDeletingAccount = false
                    if success {
                        // 注销成功后清除本地数据并退出登录
                        logoutAction()
                        // 可选：加个震动反馈
                        let generator = UINotificationFeedbackGenerator()
                        generator.notificationOccurred(.success)
                    }
                }
            } catch {
                await MainActor.run {
                    isDeletingAccount = false
                    print("注销失败: \(error.localizedDescription)")
                }
            }
        }

    // --- UI 子组件 ---

    private var headerUserInfoSection: some View {
            HStack(spacing: 0) {
                if isLoggedIn {
                    // 1. 左侧点击跳转区域
                    NavigationLink(destination: EditProfileView(nickname: username, avatarUrl: "")) {
                        userInfoContent
                            .padding(.vertical)
                            .padding(.leading)
                    }
                    
                    // 2. 右侧独立的退出按钮 (放在 NavigationLink 外面)
                    Button(action: logoutAction) {
                        Text("退出")
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.red.opacity(0.1))
                            .cornerRadius(6)
                            .foregroundColor(.red)
                    }
                    .padding(.trailing)
                    
                } else {
                    // 未登录状态保持原样
                    Button(action: { showLoginSheet = true }) {
                        userInfoContent
                            .padding()
                    }
                }
            }
            .background(Color.white)
            .cornerRadius(12)
            .padding(.horizontal)
            .buttonStyle(PlainButtonStyle())
        }

        private var userInfoContent: some View {
            HStack(spacing: 15) {
                Image(systemName: "person.circle.fill")
                    .resizable()
                    .frame(width: 60, height: 60)
                    .foregroundColor(.blue.opacity(0.6))
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(username).font(.headline).foregroundColor(.primary)
                    Text(userIdDisplay).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                // 提示可以点击进入的箭头
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.gray)
                    .padding(.trailing, 5)
            }
        }


    private var balanceBarDisplay: some View {
        HStack {
            VStack {
                Text("\(userBookCoins)").font(.headline).foregroundColor(.orange)
                Text("书币").font(.caption).foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity)
            
            Divider().frame(height: 20)
            
            VStack {
                Text("\(userBookCoupons)").font(.headline).foregroundColor(.orange)
                Text("书券").font(.caption).foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 15)
        .background(Color.white)
        .cornerRadius(12)
        .padding(.horizontal)
    }

    private func gridIconItem(icon: String, title: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 13))
                .foregroundColor(.primary)
        }
        .frame(maxWidth: .infinity)
    }

    private func menuRowItem(icon: String, title: String, trailingText: String) -> some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.gray)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(.primary)
            Spacer()
            if !trailingText.isEmpty {
                Text(trailingText).font(.caption).foregroundColor(.gray)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 14))
                .foregroundColor(.gray)
        }
        .padding()
        .contentShape(Rectangle())
    }
}
