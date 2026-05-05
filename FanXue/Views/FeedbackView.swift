import SwiftUI

struct FeedbackView: View {
    @State private var content: String = ""
    @State private var contact: String = ""
    @State private var isSubmitting = false
    @Environment(\.dismiss) var dismiss // 用于返回上一页
    
    @State private var showErrorAlert = false
    @State private var errorMessage = ""
    
    @State private var showSuccessAlert = false
    
    var body: some View {
        Form {
            Section(header: Text("反馈内容")) {
                TextEditor(text: $content)
                    .frame(height: 150)
                    .overlay(
                        Text(content.isEmpty ? "请详细描述您遇到的问题或建议..." : "")
                            .foregroundColor(.gray.opacity(0.5))
                            .padding(.top, 8)
                            .padding(.leading, 5),
                        alignment: .topLeading
                    )
            }
            
            Section(header: Text("联系方式 (选填)")) {
                TextField("手机号 / 邮箱 / 微信", text: $contact)
            }
            
            Button(action: submitFeedback) {
                if isSubmitting {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                } else {
                    Text("提交反馈").frame(maxWidth: .infinity)
                }
            }
            .disabled(content.isEmpty || isSubmitting)
        }
        .navigationTitle("意见反馈")
        .hideTabBar()
        // 错误提示弹窗
        .alert("提交提示", isPresented: $showErrorAlert) {
            Button("好的", role: .cancel) { }
        } message: {
            Text(errorMessage)
        }
        .alert("提交成功", isPresented: $showSuccessAlert) {
            // 点击确定后执行 dismiss() 返回上一页
            Button("确定", role: .cancel) {
                dismiss()
            }
        } message: {
            Text("感谢您的反馈，我们会尽快处理。")
        }
    }
    
    func submitFeedback() {
        print("开始提交反馈...")
        isSubmitting = true
        
        Task {
            do {
                // 调用 API
                let success = try await APIService.shared.postFeedback(content: content, contact: contact)
                
                await MainActor.run {
                    isSubmitting = false
                    if success {
                        print("反馈提交成功，弹出提示框")
                        showSuccessAlert = true
                    } else {
                        print("提交失败：服务器返回 false")
                        errorMessage = "提交失败，服务器暂无响应，请确保 server.js 已启动。"
                        showErrorAlert = true
                    }
                }
            } catch {
                await MainActor.run {
                    isSubmitting = false
                    print("提交报错: \(error)")
                    errorMessage = "发生错误: \(error.localizedDescription)"
                    showErrorAlert = true
                }
            }
        }
    }
}
