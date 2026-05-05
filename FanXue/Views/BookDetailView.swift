import SwiftUI
import UIKit // 1. 需要引入 UIKit 以使用 UITabBar 扩展

struct BookDetailView: View {
    let book: BookItem
    @Environment(\.dismiss) var dismiss: DismissAction
    
    @State private var isSaved = false
    @State private var isLoadingStatus = true
    @State private var isSubmitting = false
    
    var body: some View {
        VStack(spacing: 0) {
            // --- 顶部导航栏 ---
            HStack {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.left")
                        .font(.title2)
                        .padding(8)
                }
                Spacer()
                Button(action: { /* 分享逻辑 */ }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title3)
                }
            }
            .padding(.horizontal)
            .padding(.top, 10)
            .foregroundColor(.primary)
            
            ScrollView {
                VStack(spacing: 25) {
                    // --- 封面与基础信息 ---
                    HStack(alignment: .top, spacing: 20) {
                        AsyncImage(url: URL(string: book.icon)) { image in
                            image.resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            ZStack {
                                Color.gray.opacity(0.1)
                                ProgressView()
                            }
                        }
                        .frame(width: 120, height: 160)
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 5)
                        
                        VStack(alignment: .leading, spacing: 12) {
                            Text(book.title)
                                .font(.title2.bold())
                                .lineLimit(2)
                            
                            NavigationLink(destination: AuthorProfileView(authorName: book.author)) {
                                HStack(spacing: 4) {
                                    Image(systemName: "person.fill") // 加个小图标提示可点击
                                        .font(.caption)
                                    Text(book.author)
                                        .font(.subheadline)
                                }
                                .foregroundColor(.blue) // 改成蓝色提示可点击
                            }
                            
                            if let category = book.category {
                                Text(category)
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.blue.opacity(0.1))
                                    .foregroundColor(.blue)
                                    .cornerRadius(4)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal)
                    
                    // --- 简介内容 ---
                    VStack(alignment: .leading, spacing: 15) {
                        Text("内容简介")
                            .font(.headline)
                        
                        Text(book.intro)
                            .font(.body)
                            .foregroundColor(.secondary)
                            .lineSpacing(6)
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            
            
            // --- 底部固定操作栏 ---
            HStack(spacing: 15) {
                // 加入书架按钮
                Button(action: toggleBookshelfServer) {
                    HStack {
                        if isLoadingStatus || isSubmitting {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: isSaved ? .gray : .blue))
                        } else {
                            Image(systemName: isSaved ? "checkmark.circle.fill" : "plus.circle")
                            Text(isSaved ? "已在书架" : "加入书架")
                                .fontWeight(.bold)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    // 根据状态切换颜色：已加入变灰，未加入变淡蓝
                    .background(isSaved ? Color.gray.opacity(0.1) : Color.blue.opacity(0.1))
                    .foregroundColor(isSaved ? .gray : .blue)
                    .cornerRadius(12)
                }
                .disabled(isSaved || isSubmitting || isLoadingStatus)
                
                // 立即阅读按钮
                NavigationLink(destination: ReaderView(book: book)) {
                    Text("立即阅读")
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 15)
            .background(Color(.systemBackground).shadow(radius: 1))
        }
        .navigationBarHidden(true)

        .onAppear {
            checkStatusFromServer()
            
            // 强制隐藏 TabBar
            UITabBar.setTabBarHidden(true)
            
            // 【新增】延时 0.2 秒再次隐藏，防止从 ReaderView 返回时被覆盖
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                UITabBar.setTabBarHidden(true)
            }
        }
    }
    
    // MARK: - 服务器交互逻辑
    
    func checkStatusFromServer() {
        Task {
            do {
                let status = try await APIService.shared.checkBookInShelf(bookId: book.id)
                await MainActor.run {
                    self.isSaved = status
                    self.isLoadingStatus = false
                }
            } catch {
                print("获取状态失败: \(error)")
                await MainActor.run { self.isLoadingStatus = false }
            }
        }
    }
    
    func toggleBookshelfServer() {
        print("点击了加入书架按钮，当前 book.id: \(book.id)")
        
        guard !isSaved else { return }
        
        isSubmitting = true
        Task {
            do {
                let result = try await APIService.shared.addToShelf(bookId: book.id)
                print("服务器返回加入状态: \(result)")
                
                await MainActor.run {
                    if result {
                        self.isSaved = true
                        NotificationCenter.default.post(name: NSNotification.Name("RefreshBookshelf"), object: nil)
                    }
                    self.isSubmitting = false
                }
            } catch {
                print("接口请求发生错误: \(error)")
                await MainActor.run {
                    self.isSubmitting = false
                }
            }
        }
    }
}
