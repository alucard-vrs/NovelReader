
import SwiftUI

struct SettingsView: View {
    @AppStorage("novelReaderDarkMode") private var darkMode = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Toggle("Dark Mode", isOn: $darkMode)
                }

                Section("About") {
                    LabeledContent("App", value: "NovelReader")
                    LabeledContent("Version", value: "1.0")
                }
            }
            .navigationTitle("Settings")
        }
    }
}
