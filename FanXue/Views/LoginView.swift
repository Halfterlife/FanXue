import SwiftUI

struct LoginView: View {
    @Binding var isPresented: Bool
    @AppStorage("isLoggedIn") private var isLoggedIn = false
    
    @State private var account = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage = ""
    @State private var showError = false
    
    @State private var showRegister = false
    @State private var isAgreed = false

    var body: some View {
        NavigationView {
            VStack(spacing: 25) {
                Image(systemName: "book.circle.fill")
                    .resizable()
                    .frame(width: 80, height: 80)
                    .foregroundColor(.yellow)
                    .padding(.top, 40)
                
                Text("欢迎回来").font(.title2).bold()

                VStack(spacing: 15) {
                    TextField("账号 / 手机号", text: $account)
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(10)
                        .autocapitalization(.none)
                    
                    SecureField("密码", text: $password)
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(10)
                }
                .padding(.horizontal)
                HStack(spacing: 5) {
                                    Button(action: { isAgreed.toggle() }) {
                                        Image(systemName: isAgreed ? "checkmark.circle.fill" : "circle")
                                            .foregroundColor(isAgreed ? .yellow : .gray)
                                    }
                    HStack(spacing: 0) {
                        Text("我已阅读并同意 ")
                            .foregroundColor(.gray)
                        
                        Link("用户协议", destination: URL(string: "https://halfterlife.github.io/brightworld-entertainment/terms.html")!)
                            .foregroundColor(.blue)
                        
                        Text(" 和 ")
                            .foregroundColor(.gray)
                        
                        Link("隐私政策", destination: URL(string: "https://halfterlife.github.io/brightworld-entertainment/privacy.html")!)
                            .foregroundColor(.blue)
                    }
                    .font(.footnote)
                                        .foregroundColor(.gray)
                                        .tint(.blue) // 链接文字颜色
                                    Spacer()
                                }
                                .padding(.horizontal, 20)

                Button(action: loginAction) {
                    Group {
                        if isLoading {
                            ProgressView().tint(.white)
                        } else {
                            Text("登录").bold()
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.yellow)
                    .foregroundColor(.black)
                    .cornerRadius(12)
                }
                .padding(.horizontal)
                .disabled(isLoading || account.isEmpty || password.isEmpty)
                
                Spacer()
                
                HStack {
                    Text("没有账号？")
                    Button(action: { showRegister = true }) {
                        Text("立即注册").foregroundColor(.blue)
                    }
                }
                .font(.footnote)
                .padding(.bottom, 20)
            }
            .navigationTitle("账号登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { isPresented = false }
                }
            }

            .sheet(isPresented: $showRegister) {
                RegisterView(isLoginViewPresented: $isPresented)
            }
            .alert("登录失败", isPresented: $showError) {
                Button("好", role: .cancel) { }
            } message: {
                Text(errorMessage)
            }
        }
    }

    func loginAction() {
        if !isAgreed {
                    errorMessage = "请先阅读并勾选同意《用户协议》与《隐私政策》"
                    showError = true
                    return
                }
        isLoading = true
        Task {
            do {
                let token = try await APIService.shared.login(username: account, password: password)
                await MainActor.run {
                    UserDefaults.standard.set(token, forKey: "user_token")
                    isLoggedIn = true
                    isLoading = false
                    isPresented = false
                }
                // 找到这里：
                } catch {
                    print("登录失败真实原因: \(error)")
                    
                    await MainActor.run {
                        isLoading = false
                        errorMessage = "账号或密码错误"
                        showError = true
                    }
                }
        }
    }
}
