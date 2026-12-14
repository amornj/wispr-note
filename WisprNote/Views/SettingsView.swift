import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 5
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("OpenThai 2.1 ASR Offline", systemImage: "waveform")
                    Label("ChindaMT 0.8B", systemImage: "character.bubble")
                    Label(model.modelsReady ? "Models bundled · No connection needed" : "Models missing · Run the Mac setup", systemImage: model.modelsReady ? "checkmark.shield" : "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(model.modelsReady ? Color.mint : Color.orange)
                } header: { Text("On your iPhone") } footer: {
                    Text("All speech uses OpenThai, including mixed Thai–English. Translation runs only when selected. Audio is held in memory and discarded after processing.")
                }
                Section {
                    setupStep("1", "Enable the keyboard", detail: "iPhone Settings → General → Keyboard → Keyboards → Add New Keyboard → Wispr Note.")
                    setupStep("2", "Allow Full Access", detail: "Select Wispr Note in that list and turn on Allow Full Access. This lets the keyboard communicate with the app; your audio and text stay on your iPhone.")
                    setupStep("3", "Start a session here", detail: "Then return to your text field, hold the globe key, and choose Wispr Note. Tap its microphone, speak, and tap Stop to insert your transcript.")
                    Button("Open iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                } header: { Text("Keyboard setup") } footer: {
                    Text("iOS does not allow a keyboard to turn on the microphone itself. Start a session in this app first. Password fields and some apps do not support third-party keyboards.")
                }
                Section {
                    Picker("Session length", selection: $minutes) {
                        Text("1 minute").tag(1); Text("5 minutes").tag(5); Text("15 minutes").tag(15)
                    }.disabled(model.keyboardSessionActive)
                    if model.keyboardSessionActive {
                        if let expiry = model.sessionExpires { LabeledContent("Ends at", value: expiry.formatted(date: .omitted, time: .shortened)) }
                        Button("End keyboard session", role: .destructive) { model.endKeyboardSession() }
                    } else {
                        Button { Task { await model.startKeyboardSession(minutes: minutes) } } label: {
                            Label("Start keyboard session", systemImage: "mic.badge.plus")
                        }.disabled(model.busy || !model.modelsReady)
                    }
                } header: { Text("Dictate in other apps") } footer: {
                    Text("The microphone stays active during the session, including between dictations, so iOS shows its orange indicator. Audio between dictations is discarded. End the session any time; calls and microphone interruptions end it automatically.")
                }
                if let error = model.error { Section { Text(error).foregroundStyle(.red) } }
                Section("About") {
                    Text("Wispr Note 1.0 · Personal iPhone workspace")
                    Text("Review names, numbers and translations before sharing.").font(.caption).foregroundStyle(.secondary)
                    NavigationLink("Model and runtime notices") { NoticesView() }
                }
            }.navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.tint(Palette.accent)
    }
    private func setupStep(_ number: String, _ title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number).font(.caption.weight(.bold)).foregroundStyle(Palette.accent)
                .frame(width: 26, height: 26).background(Palette.accent.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.subheadline.weight(.medium)); Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 5)
    }
}
private struct NoticesView: View {
    private var text: String {
        guard let url = Bundle.main.url(forResource: "Licenses", withExtension: nil),
              let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)?.allObjects as? [URL] else { return "See THIRD-PARTY-NOTICES.md in the source project." }
        return files.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { file in
            guard let body = try? String(contentsOf: file, encoding: .utf8) else { return nil }
            return "\(file.lastPathComponent)\n\n\(body)"
        }.joined(separator: "\n\n────────────────\n\n")
    }
    var body: some View { ScrollView { Text(text).font(.caption.monospaced()).textSelection(.enabled).padding() }.navigationTitle("Notices") }
}
