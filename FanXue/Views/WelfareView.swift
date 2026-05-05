import SwiftUI

struct WelfareView: View {
    @State private var consecutiveDays: Int = 0
    @State private var todayCheckedIn: Bool = false
    @State private var readingMinutes: Int = 0
    @State private var isLoading: Bool = true
    @State private var showSuccessAlert = false
    @State private var lastRewardAmount = 0
    @State private var showErrorAlert = false
    @State private var errorMessage = ""
    
    
    @AppStorage("userBookCoupons") private var userBookCoupons: Int = 0

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // 1. 签到卡片 (UI 强化)
                    checkInCard
                    
                    // 2. 每日阅读任务 (逻辑优化)
                    readingTaskCard
                    
                    // 3. 活动规则说明
                    ruleSection
                }
                .padding(.vertical)
            }
            .background(Color(.systemGray6))
            .navigationTitle("福利中心")
            .onAppear {
                UITabBar.setTabBarHidden(false)
                
                syncWithServer()
            }
            .alert("签到成功", isPresented: $showSuccessAlert) {
                Button("太棒了", role: .cancel) { }
            } message: {
                Text("恭喜获得 \(lastRewardAmount) 书券，坚持签到奖励更多哦！")
            }
            .alert("提示", isPresented: $showErrorAlert) { Button("确定", role: .cancel) { } } message: { Text(errorMessage) }
        }
    }

    // MARK: - UI 组件库

    private var checkInCard: some View {
        VStack(spacing: 15) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("连续签到").font(.subheadline).foregroundColor(.secondary)
                    Text("\(consecutiveDays) 天")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundColor(.orange)
                }
                Spacer()
                let nextReward = calculateReward(for: consecutiveDays + 1)
                VStack(alignment: .trailing) {
                    Text("明天领 \(nextReward) 书券")
                        .font(.caption).bold()
                        .padding(8).background(Color.orange.opacity(0.1))
                        .cornerRadius(8).foregroundColor(.orange)
                }
            }
            
            Button(action: handleCheckIn) {
                ZStack {
                    if isLoading {
                        ProgressView().tint(.white)
                    } else {
                        // 根据 todayCheckedIn 动态切换文字
                        Text(todayCheckedIn ? "明天再来" : "立即签到 (+\(calculateReward(for: consecutiveDays + 1))书券)")
                            .bold()
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                // 根据状态变色：签过后变成灰色
                .background(todayCheckedIn ? Color.gray.opacity(0.5) : Color.orange)
                .foregroundColor(.white)
                .cornerRadius(16)
            }
            .disabled(todayCheckedIn || isLoading) // 签过后禁用按钮
        }
        .padding().background(Color.white).cornerRadius(20).padding(.horizontal)
    }

    private var readingTaskCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("每日阅读任务").font(.headline)
                Spacer()
                Text("今日已读 \(readingMinutes) 分钟").font(.caption).foregroundColor(.secondary)
            }
            
            taskRow(title: "阅读10分钟", reward: 10, current: readingMinutes, target: 10)
            Divider()
            taskRow(title: "阅读30分钟", reward: 30, current: readingMinutes, target: 30)
            Divider()
            taskRow(title: "阅读60分钟", reward: 50, current: readingMinutes, target: 60)
        }
        .padding().background(Color.white).cornerRadius(20).padding(.horizontal)
    }

    private var ruleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("活动规则：").font(.caption.bold())
            Text("• 签到奖励随天数递增，最高30书券/日。").font(.caption2)
            Text("• 断签会导致天数归零，请务必保持习惯。").font(.caption2)
            Text("• 阅读奖励实时发放，如有延迟请尝试下拉刷新。").font(.caption2)
        }
        .foregroundColor(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 30)
    }

    // --- 逻辑函数 ---

    private func calculateReward(for day: Int) -> Int {
        min(day * 5, 30)
    }

    private func taskRow(title: String, reward: Int, current: Int, target: Int) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline).bold()
                Text("奖励: \(reward) 书券").font(.caption).foregroundColor(.orange)
            }
            Spacer()
            if current >= target {
                Label("已领取", systemImage: "checkmark.seal.fill").foregroundColor(.green).font(.subheadline.bold())
            } else {
                VStack(alignment: .trailing) {
                    ProgressView(value: min(Double(current), Double(target)), total: Double(target))
                        .frame(width: 80).tint(.orange)
                    Text("\(current)/\(target) min").font(.system(size: 10)).foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: - 服务器同步

    private func syncWithServer() {
        // 1. 先从本地获取当前登录的用户名
        let name = UserDefaults.standard.string(forKey: "username") ?? ""
        
        if name.isEmpty { return } // 如果没登录，直接返回
        
        isLoading = true
        Task {
            do {
                // 2. 将用户名传给 API
                let status = try await APIService.shared.getWelfareStatus(username: name)
                
                await MainActor.run {
                    self.consecutiveDays = status.streak
                    self.todayCheckedIn = status.todayChecked
                    self.readingMinutes = status.readMins
                    self.isLoading = false
                }
            } catch {
                print("同步失败: \(error)")
                await MainActor.run { self.isLoading = false }
            }
        }
    }

    private func handleCheckIn() {
        isLoading = true
        Task {
            do {
                let result = try await APIService.shared.submitCheckIn()
                await MainActor.run {
                    self.lastRewardAmount = result.reward
                    // 直接使用服务器计算后的新总额，最保险
                    self.userBookCoupons = result.newTotal
                    self.todayCheckedIn = true
                    self.consecutiveDays += 1
                    self.isLoading = false
                    self.showSuccessAlert = true
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    // 这里的错误信息可以根据后端返回的错误动态显示
                    // 如果后端返回 400 且没有具体 JSON，我们就显示默认提醒
                    self.errorMessage = "今天已经签到过了，请明天再来吧！"
                    self.showErrorAlert = true
                }
            }
        }
    }
}
