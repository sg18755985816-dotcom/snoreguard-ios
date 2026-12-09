import SwiftUI

struct AuthView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var isRegisterMode = false
    @State private var username = ""
    @State private var displayName = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isSubmitting = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Picker("模式", selection: $isRegisterMode) {
                    Text("登录").tag(false)
                    Text("注册新账号").tag(true)
                }
                .pickerStyle(.segmented)

                VStack(spacing: 12) {
                    TextField("用户名（英文字母/数字）", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(SleepTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    if isRegisterMode {
                        TextField("昵称（报告显示名）", text: $displayName)
                            .padding(12)
                            .background(SleepTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    SecureField("密码（至少 6 位）", text: $password)
                        .padding(12)
                        .background(SleepTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(SleepTheme.heavyCoral)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    Task { await submit() }
                } label: {
                    if isSubmitting {
                        ProgressView().tint(SleepTheme.goldInk)
                    } else {
                        Text(isRegisterMode ? "创建华为云账号" : "立即登录")
                            .font(.headline)
                            .foregroundColor(SleepTheme.goldInk)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(SleepTheme.lunarGold)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .disabled(isSubmitting || username.count < 3 || password.count < 6)

                Spacer()
            }
            .padding(20)
            .background(SleepTheme.background.ignoresSafeArea())
            .navigationTitle(isRegisterMode ? "注册账号" : "登录华为云")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func submit() async {
        isSubmitting = true
        errorMessage = nil
        do {
            if isRegisterMode {
                try await appState.register(username: username, password: password, displayName: displayName)
            } else {
                try await appState.login(username: username, password: password)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
        isSubmitting = false
    }
}
