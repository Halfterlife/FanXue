import SwiftUI

// MARK: - 数据模型
struct ChapterResponse: Codable {
    let title: String?
    let content: String?
    let order: Int?
}

struct ChapterBrief: Codable, Identifiable {
    var id: Int { order }
    let title: String
    let order: Int
}

// MARK: - 主视图
struct ReaderView: View {
    let book: BookItem
    @Environment(\.dismiss) var dismiss
    @Environment(\.scenePhase) var scenePhase
    
    // UI 状态
    @State private var showControls = false
    @State private var fontSize: CGFloat = 18
    @State private var selectedTheme: Color = .white
    @State private var showDirectory = false
    
    // 订阅相关 UI 状态
    @State private var showUnlockModal = false
    @State private var userCoins = 0
    @State private var userCoupons = 0
    @State private var showStore = false
    
    // 批量订阅状态
    @State private var selectedBatchOption = 1
    @State private var customAmount = 1
    @State private var batchPrice = 0
    @State private var batchCount = 0
    @State private var isCalculatingPrice = false
    
    // 核心数据状态
    @State private var chapterTitle: String = ""
    @State private var realContent: String = ""
    @State private var currentOrder: Int = 1
    @State private var isLoading: Bool = true
    @State private var isSwitching: Bool = false
    @State private var directory: [ChapterBrief] = []
    
    let timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    
    private var textColor: Color { selectedTheme == .white ? .black : .white }
    private var maxOrder: Int { directory.last?.order ?? 0 }

    var body: some View {
        ZStack {
            selectedTheme.ignoresSafeArea()
            
            if isLoading {
                VStack(spacing: 20) {
                    ProgressView().scaleEffect(1.5)
                    Text("正在获取章节...").foregroundColor(textColor)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 25) {
                            Color.clear.frame(height: 1).id("READER_TOP")
                            
                            VStack(alignment: .leading, spacing: 10) {
                                Text(book.title).font(.caption).foregroundColor(.gray)
                                Text(chapterTitle)
                                    .font(.system(size: 34, weight: .bold))
                                    .foregroundColor(textColor)
                            }
                            
                            Text(realContent)
                                .font(.system(size: fontSize))
                                .lineSpacing(10)
                                .foregroundColor(textColor)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            
                            bottomAutoLoadView
                            Color.clear.frame(height: 100)
                        }
                        .padding(.horizontal, 20)
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation { showControls.toggle() } }
                    }
                    .onChange(of: currentOrder) { _ in
                        DispatchQueue.main.async {
                            withAnimation(.none) { proxy.scrollTo("READER_TOP", anchor: .top) }
                        }
                    }
                }
            }
            
            if showUnlockModal { unlockOverlayView }
            if showControls { controlsOverlay }
        }
        .navigationBarHidden(true)
        .edgesIgnoringSafeArea(.bottom)
        .statusBar(hidden: !showControls)
        .sheet(isPresented: $showDirectory) { directoryListView }
        .sheet(isPresented: $showStore) { StoreView() }
        .onAppear {
            DispatchQueue.main.async { UITabBar.setTabBarHidden(true) }
            fetchDirectory { loadSavedProgress() }
            Task {
                            await APIService.shared.addToHistory(bookId: book.id)
                        }
        }
        // 接收计时器事件，每分钟上报一次
        .onReceive(timer) { _ in
            // 1. 必须在 App 处于活跃状态 (不在后台)
            guard scenePhase == .active else { return }

            // 2. 必须没有打开遮挡阅读的弹窗 (目录、商店、订阅弹窗)
            // 注意：showControls (菜单栏) 显示时通常也算在阅读，所以可以不排斥 showControls
            if showDirectory || showStore || showUnlockModal {
                return
            }

            // 3. 必须不是在加载中
            if isLoading { return }

            Task {
                print("上报阅读时长 +1 分钟")
                await APIService.shared.reportReadingTime(minutes: 1)
            }
        }
    }
    
    // MARK: - 自动翻页逻辑
    private var bottomAutoLoadView: some View {
        VStack(spacing: 0) {
            if !directory.isEmpty && currentOrder < maxOrder {
                if isSwitching {
                    HStack {
                        ProgressView()
                        Text(" 正在加载下一章...").foregroundColor(.gray)
                    }
                    .frame(height: 80)
                } else {
                    GeometryReader { geo in
                        let minY = geo.frame(in: .global).minY
                        let screenHeight = UIScreen.main.bounds.height
                        Color.clear.onChange(of: minY) { newValue in
                            if newValue < screenHeight - 40 && !isSwitching && newValue > 0 {
                                fetchChapterData(order: currentOrder + 1)
                            }
                        }
                    }
                    .frame(height: 60)
                }
            } else if !directory.isEmpty {
                VStack(spacing: 15) {
                    Divider()
                    Text("—— 全书完 ——").font(.headline).foregroundColor(.gray)
                }
                .frame(height: 150).padding(.top, 40)
            }
        }
    }

    // MARK: - 数据请求
    private func fetchChapterData(order: Int) {
        guard !isSwitching else { return }
        if !directory.isEmpty && order > maxOrder { return }
        if order < 1 { return }
        
        isSwitching = true
        
        if let cachedChapter = CacheManager.instance.getChapter(bookId: book.id, order: order) {
                    print("命中缓存: 第 \(order) 章")
                    self.chapterTitle = cachedChapter.title ?? "第 \(order) 章"
                    self.realContent = cachedChapter.content ?? ""
                    self.currentOrder = order
                    self.isLoading = false
                    self.showControls = false
                    self.isSwitching = false
                    
                    UserDefaults.standard.set(order, forKey: "progress_\(book.id)")
                    
                    // 🎯 优化 2: 既然当前章已经在本地了，那就顺手静默预加载下一章
                    preloadNextChapter(currentOrder: order)
                    return
                }
        
        Task {
            // 先只检查单章权限
            do {
                // 注意：这里元组多了个参数，记得对应 APIService 的修改
                let (unlocked, _, _, coins, coupons) = try await APIService.shared.checkChapterAccess(bookId: book.id, order: order)
                
                await MainActor.run {
                    self.userCoins = coins
                    self.userCoupons = coupons
                    if unlocked {
                        performLoad(order: order)
                    } else {
                        self.isLoading = false
                        self.isSwitching = false
                        // 默认选中单章订阅
                        self.selectedBatchOption = 1
                        self.updateBatchPrice() // 初始化价格
                        self.showUnlockModal = true
                    }
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.isSwitching = false
                }
            }
        }
    }
    
    private func performLoad(order: Int) {
            let urlString = "http://112.124.52.158:3001/api/chapters/detail?bookId=\(book.id)&order=\(order)"
            guard let url = URL(string: urlString) else { isSwitching = false; return }
            
            URLSession.shared.dataTask(with: url) { data, _, _ in
                DispatchQueue.main.async { // 这里的延时可以去掉了，因为有缓存不需要故意拖慢
                    defer { self.isSwitching = false }
                    
                    if let data = data,
                       let res = try? JSONDecoder().decode(ChapterResponse.self, from: data),
                       let content = res.content {
                        
                        // 优化 3: 下载成功后，写入本地缓存
                        CacheManager.instance.saveChapter(bookId: book.id, order: order, title: res.title ?? "", content: content)
                        
                        self.chapterTitle = res.title ?? "第 \(order) 章"
                        self.realContent = content
                        self.currentOrder = order
                        self.isLoading = false
                        self.showControls = false
                        
                        UserDefaults.standard.set(order, forKey: "progress_\(book.id)")
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        
                        // 优化 4: 下载完这一章，静默预加载下一章
                        self.preloadNextChapter(currentOrder: order)
                    }
                }
            }.resume()
        }
    
    private func preloadNextChapter(currentOrder: Int) {
            let nextOrder = currentOrder + 1
            // 如果下一章已经有缓存了，就不浪费流量了
            if CacheManager.instance.isCached(bookId: book.id, order: nextOrder) { return }
            
            print("开始预加载第 \(nextOrder) 章...")
            Task {
                // 1. 查权限 (如果没解锁就不预加载了)
                // 注意：这里用 guard let 解包 try? 的结果
                guard let (unlocked, _, _, _, _) = try? await APIService.shared.checkChapterAccess(bookId: book.id, order: nextOrder), unlocked else { return }
                
                // 2. 下载内容
                let urlString = "http://112.124.52.158:3001/api/chapters/detail?bookId=\(book.id)&order=\(nextOrder)"
                guard let url = URL(string: urlString) else { return }
                
                // 修复点：使用 if let 或 guard let 来解包 (data, response)
                if let (data, _) = try? await URLSession.shared.data(from: url),
                   let res = try? JSONDecoder().decode(ChapterResponse.self, from: data),
                   let content = res.content {
                    
                    // 3. 存缓存
                    CacheManager.instance.saveChapter(bookId: book.id, order: nextOrder, title: res.title ?? "", content: content)
                    print("预加载完成: 第 \(nextOrder) 章")
                }
            }
        }
    
    // 更新批量价格
    private func updateBatchPrice() {
        isCalculatingPrice = true
        let count: Int
        switch selectedBatchOption {
        case 0: count = customAmount // 自定义
        case 1: count = 1
        case 2: count = 20
        case 3: count = 100
        case 4: count = 99999 // 全部
        default: count = 1
        }
        
        Task {
            do {
                let res = try await APIService.shared.checkBatchAccess(
                    bookId: book.id,
                    startOrder: currentOrder + 1, // 当前想看的这一章是 +1
                    count: count
                )
                await MainActor.run {
                    self.batchPrice = res.totalPrice
                    self.batchCount = res.chapterCount
                    self.userCoins = res.userCoins
                    self.userCoupons = res.userCoupons ?? 0
                    self.isCalculatingPrice = false
                }
            } catch {
                await MainActor.run { self.isCalculatingPrice = false }
            }
        }
    }
    


    private func handleConfirmSubscribe() {
        // 判断余额 (书币 + 书券 是否足够)
        if (userCoins + userCoupons) < batchPrice {
            showStore = true
            return
        }
        
        let count: Int
        switch selectedBatchOption {
        case 0: count = customAmount
        case 1: count = 1
        case 2: count = 20
        case 3: count = 100
        case 4: count = 99999
        default: count = 1
        }
        
        Task {
            let success = await APIService.shared.unlockBatch(
                bookId: book.id,
                startOrder: currentOrder + 1,
                count: count
            )
            await MainActor.run {
                if success {
                    self.showUnlockModal = false
                    self.isSwitching = false
                    fetchChapterData(order: currentOrder + 1)
                }
            }
        }
    }

    private func fetchDirectory(completion: (() -> Void)? = nil) {
        let urlString = "http://112.124.52.158:3001/api/books/\(book.id)/chapters"
        guard let url = URL(string: urlString) else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            if let data = data,
               let list = try? JSONDecoder().decode([ChapterBrief].self, from: data) {
                DispatchQueue.main.async {
                    self.directory = list.sorted(by: { $0.order < $1.order })
                    completion?()
                }
            }
        }.resume()
    }

    private func loadSavedProgress() {
        let saved = UserDefaults.standard.integer(forKey: "progress_\(book.id)")
        fetchChapterData(order: saved > 0 ? saved : 1)
    }

    // MARK: - 订阅弹窗 UI
    private var unlockOverlayView: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            
            VStack(spacing: 20) {
                // 顶部标题
                HStack {
                    Text("订阅章节")
                        .font(.title3)
                        .bold()
                    Spacer()
                    Button {
                        showUnlockModal = false
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(.gray)
                    }
                }
                
                Divider()
                
                Text("本章尚未订阅，请选择订阅方案支持作者")
                    .font(.caption)
                    .foregroundColor(.gray)
                
                // 选项网格
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    subscribeOptionButton(title: "单章订阅", sub: "本章", tag: 1)
                    subscribeOptionButton(title: "后20章", sub: "批量", tag: 2)
                    subscribeOptionButton(title: "后100章", sub: "批量", tag: 3)
                    subscribeOptionButton(title: "剩余全部", sub: "一键全订", tag: 4)
                }
                
                // 自定义选项
                HStack {
                    Text("自定义:")
                    Stepper("后 \(customAmount) 章", value: $customAmount, in: 1...1000)
                        .onChange(of: customAmount) { _ in
                            selectedBatchOption = 0
                            updateBatchPrice()
                        }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(selectedBatchOption == 0 ? Color.blue : Color.gray.opacity(0.3), lineWidth: 1)
                )
                .onTapGesture {
                    selectedBatchOption = 0
                    updateBatchPrice()
                }
                
                Divider()
                
                // 底部信息和按钮
                VStack(spacing: 12) {
                    HStack {
                        Text("共 \(batchCount) 章")
                            .font(.caption)
                            .foregroundColor(.gray)
                        Spacer()
                        if isCalculatingPrice {
                            ProgressView()
                        } else {
                            // ✅ 显示混合支付价格
                            paymentDetailView
                        }
                    }
                    
                    Button(action: handleConfirmSubscribe) {
                        Text((userCoins + userCoupons) >= batchPrice ? "确认订阅" : "余额不足，去充值")
                            .bold()
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background((userCoins + userCoupons) >= batchPrice ? Color.blue : Color.orange)
                            .foregroundColor(.white)
                            .cornerRadius(25)
                    }
                    
                    Text("余额: \(userCoins) 书币 + \(userCoupons) 书券")
                        .font(.caption)
                        .foregroundColor(.gray)
                }
            }
            .padding(25)
            .background(Color(uiColor: .systemBackground))
            .cornerRadius(20)
            .padding(.horizontal, 20)
        }
    }
    
    // ✅ 混合支付价格展示
    private var paymentDetailView: some View {
        HStack(spacing: 4) {
            let couponDeduct = min(batchPrice, userCoupons)
            let coinDeduct = batchPrice - couponDeduct
            
            if coinDeduct > 0 && couponDeduct > 0 {
                // 混合支付
                Text("\(coinDeduct)书币 + \(couponDeduct)书券")
                    .font(.headline)
                    .foregroundColor(.orange)
            } else if coinDeduct > 0 {
                // 纯书币
                Text("\(coinDeduct) 书币")
                    .font(.headline)
                    .foregroundColor(.orange)
            } else {
                // 纯书券
                Text("\(couponDeduct) 书券")
                    .font(.headline)
                    .foregroundColor(.red)
            }
        }
    }
    
    // 选项按钮组件 (保持不变)
    private func subscribeOptionButton(title: String, sub: String, tag: Int) -> some View {
        Button {
            selectedBatchOption = tag
            updateBatchPrice()
        } label: {
            VStack(spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .bold()
                    .foregroundColor(selectedBatchOption == tag ? .blue : .primary)
                Text(sub)
                    .font(.caption2)
                    .foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(selectedBatchOption == tag ? Color.blue : Color.gray.opacity(0.3), lineWidth: selectedBatchOption == tag ? 2 : 1)
                    .background(selectedBatchOption == tag ? Color.blue.opacity(0.05) : Color.clear)
            )
        }
    }

    // MARK: - 阅读器控制层 (保持不变)
    private var controlsOverlay: some View {
        VStack {
            HStack {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.left").font(.title2).foregroundColor(.primary)
                }
                Spacer()
                Text(book.title).font(.headline).lineLimit(1)
                Spacer()
                Button(action: { showDirectory = true }) {
                    Image(systemName: "list.bullet").font(.title2).foregroundColor(.primary)
                }
            }
            .padding()
            .background(Color(uiColor: .systemBackground).opacity(0.95))
            
            Spacer()
            
            VStack(spacing: 25) {
                HStack {
                    Button("上一章") { fetchChapterData(order: currentOrder - 1) }
                        .disabled(currentOrder <= 1)
                    Spacer()
                    Text("第 \(currentOrder) / \(maxOrder) 章").font(.caption)
                    Spacer()
                    Button("下一章") { fetchChapterData(order: currentOrder + 1) }
                        .disabled(currentOrder >= maxOrder)
                }
                
                HStack(spacing: 40) {
                    Button(action: { fontSize -= 1 }) { Image(systemName: "textformat.size.smaller") }
                    Button(action: { fontSize += 1 }) { Image(systemName: "textformat.size.larger") }
                    Spacer()
                    Button(action: { selectedTheme = (selectedTheme == .white ? Color(white: 0.15) : .white) }) {
                        Image(systemName: selectedTheme == .white ? "moon.fill" : "sun.max.fill")
                    }
                }
                .font(.title3).foregroundColor(.primary)
            }
            .padding()
            .background(Color(uiColor: .systemBackground).opacity(0.95))
            .padding(.bottom, 30)
        }
        .edgesIgnoringSafeArea(.bottom)
    }
    
    // 目录视图 (保持不变)
    private var directoryListView: some View {
        NavigationView {
            List(directory) { item in
                Button {
                    showDirectory = false
                    fetchChapterData(order: item.order)
                } label: {
                    HStack {
                        Text("第 \(item.order) 章")
                            .foregroundColor(.gray)
                            .frame(width: 60, alignment: .leading)
                        Text(item.title)
                            .font(.system(size: 17, weight: currentOrder == item.order ? .bold : .regular))
                            .foregroundColor(currentOrder == item.order ? .blue : .primary)
                        Spacer()
                        if item.order > 5 {
                            Image(systemName: "lock.fill").font(.caption).foregroundColor(.gray)
                        }
                    }
                }
            }
            .navigationTitle("目录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("关闭") { showDirectory = false } }
        }
    }
}
