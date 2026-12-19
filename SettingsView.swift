
import SwiftUI

struct SettingsView: View {
    @AppStorage("novelReaderDarkMode") private var darkMode = false
    @StateObject private var authManager = WTRLabAuthManager()
    @State private var showWTRLabLogin = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Toggle("Dark Mode", isOn: $darkMode)
                }

                Section("Accounts") {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            Image(systemName: authManager.hasSavedSession
                                  ? "checkmark.shield.fill"
                                  : "lock.shield")
                                .font(.title2)
                                .foregroundStyle(
                                    authManager.hasSavedSession ? .green : .indigo
                                )

                            VStack(alignment: .leading, spacing: 4) {
                                Text("WTR-LAB account")
                                    .font(.headline)

                                Text(authManager.statusMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()
                        }

                        Button {
                            showWTRLabLogin = true
                        } label: {
                            Label(
                                authManager.hasSavedSession
                                    ? "Refresh sign-in"
                                    : "Sign in to WTR-LAB",
                                systemImage: "person.crop.circle.badge.checkmark"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        if authManager.hasSavedSession {
                            Button(role: .destructive) {
                                Task {
                                    await authManager.signOut()
                                }
                            } label: {
                                Label(
                                    "Sign out",
                                    systemImage: "rectangle.portrait.and.arrow.right"
                                )
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }

                Section("About") {
                    LabeledContent("App", value: "NovelReader")
                    LabeledContent("Version", value: "1.0")
                }
            }
            .navigationTitle("Settings")
            .task {
                await authManager.restoreSession()
            }
            .sheet(isPresented: $showWTRLabLogin) {
                WTRLabLoginView(authManager: authManager)
            }
        }
    }
}
