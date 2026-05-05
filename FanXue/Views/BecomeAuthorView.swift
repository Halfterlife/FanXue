
import SwiftUI

struct BecomeAuthorView: View {
    @State private var realName = ""
    @State private var contact = ""
    @State private var intro = ""
    @State private var isSubmitting = false
    @State private var showToast = false
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        Form {
            Section(header: Text("基本信息")) {
                TextField("真实姓名", text: $realName)
                TextField("联系方式 (微信/手机)", text: $contact)
            }
            
            Section(header: Text("创作经历")) {
                TextEditor(text: $intro)
                    .frame(height: 100)
                    .overlay(
                        Text(intro.isEmpty ? "简单介绍一下您的创作经历..." : "")
                            .foregroundColor(.gray.opacity(0.5))
                            .padding(.leading, 5)
                            .padding(.top, 8),
                        alignment: .topLeading
                    )
            }
            
            Button(action: submitApplication) {
                HStack {
                    Spacer()
                    if isSubmitting {
                        ProgressView()
                    } else {
                        Text("提交申请")
                            .fontWeight(.bold)
                    }
                    Spacer()
                }
            }
            .disabled(realName.isEmpty || contact.isEmpty || isSubmitting)
        }
        .navigationTitle("成为作者")
        .hideTabBar()
        .alert("提交成功", isPresented: $showToast) {
            Button("好的") { presentationMode.wrappedValue.dismiss() }
        } message: {
            Text("您的申请已发送，管理员将尽快与您联系。")
        }
    }
    
    func submitApplication() {
        isSubmitting = true
        Task {
            do {
                let success = try await APIService.shared.applyAuthor(realName: realName, contact: contact, intro: intro)
                await MainActor.run {
                    isSubmitting = false
                    if success { showToast = true }
                }
            } catch {
                await MainActor.run { isSubmitting = false }
            }
        }
    }
}
