import SwiftUI

enum Palette {
    static let background = Color(red: 0.063, green: 0.071, blue: 0.09)
    static let panel = Color(red: 0.105, green: 0.102, blue: 0.14)
    static let accent = Color(red: 0.75, green: 0.64, blue: 0.95)
    static let muted = Color(red: 0.63, green: 0.59, blue: 0.70)
}

struct WorkspaceView: View {
    @EnvironmentObject private var model: AppModel
    @State private var settings = false
    @State private var records = false
    @FocusState private var editing: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                header
                HStack(spacing: 5) {
                    modeButton("Transcript", selected: !model.showTranslation) { model.selectOutput(translation: false) }
                    modeButton("Translation", selected: model.showTranslation) { model.selectOutput(translation: true) }
                }.padding(5).background(Palette.panel, in: RoundedRectangle(cornerRadius: 15))
                if model.showTranslation {
                    HStack {
                        Text("Translate text").font(.caption).foregroundStyle(Palette.muted)
                        Spacer()
                        Menu {
                            ForEach(TranslationDirection.allCases) { direction in
                                Button(direction.label) { model.changeDirection(direction) }
                            }
                        } label: {
                            Label(model.direction.label, systemImage: "chevron.down").font(.caption.weight(.medium))
                        }.disabled(model.busy)
                    }.padding(.horizontal, 5)
                }
                if let error = model.error {
                    HStack(alignment: .top) {
                        Image(systemName: "exclamationmark.circle")
                        Text(error).font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                        Button { model.error = nil } label: { Image(systemName: "xmark") }.accessibilityLabel("Dismiss error")
                    }.foregroundStyle(Color(red: 1, green: 0.76, blue: 0.82)).padding(13)
                        .background(Color.red.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                }
                editor
                recorder
                Text("Thai + English · Entirely on your iPhone")
                    .font(.caption2).foregroundStyle(Palette.muted).padding(.bottom, 2)
            }
            .padding(.horizontal, 18).padding(.top, 8)
            .background(Palette.background)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false } }
            }
            .sheet(isPresented: $settings) { SettingsView().environmentObject(model) }
            .navigationDestination(isPresented: $records) { RecordsView().environmentObject(model) }
            .onReceive(NotificationCenter.default.publisher(for: .showKeyboardSetup)) { _ in settings = true }
        }.tint(Palette.accent)
    }
    private var header: some View {
        HStack(spacing: 9) {
            Image(systemName: "waveform").foregroundStyle(Palette.accent).font(.title3.weight(.semibold))
            Text("wispr note").font(.system(size: 22, weight: .semibold, design: .rounded)).tracking(-0.6)
            Spacer(minLength: 4)
            Button { editing = false; records = true } label: {
                Image(systemName: "text.book.closed").font(.title3).frame(width: 40, height: 44)
            }.accessibilityLabel("Records").disabled(model.busy)
            Button { editing = false; settings = true } label: {
                HStack(spacing: 6) {
                    Circle().fill(model.modelsReady ? Color.mint : Color.orange).frame(width: 6, height: 6)
                    Text("On device").font(.caption2.weight(.medium))
                    Image(systemName: "slider.horizontal.3").font(.callout)
                }.padding(.horizontal, 10).frame(height: 38).background(Palette.panel, in: Capsule())
            }.accessibilityLabel("Settings and keyboard setup")
        }.foregroundStyle(.primary)
    }
    private func modeButton(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 12)
                .foregroundStyle(selected ? Color.white : Palette.muted)
                .background(selected ? Palette.accent.opacity(0.19) : .clear, in: RoundedRectangle(cornerRadius: 11))
        }.disabled(model.busy)
    }
    private var editor: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Text(model.phase == .recording ? "LISTENING" : model.showTranslation ? "TRANSLATION" : "TRANSCRIPT")
                    .font(.system(size: 10, weight: .semibold)).tracking(1.5).foregroundStyle(Palette.muted)
                Spacer()
                Button { editing = false; model.saveCurrent() } label: {
                    Label(model.currentIsSaved ? "Saved" : "Save", systemImage: model.currentIsSaved ? "checkmark.circle" : "square.and.arrow.down")
                        .font(.caption)
                }.disabled(!model.canSave || model.currentIsSaved).accessibilityLabel("Save note to Records")
                Button { model.copyOutput() } label: { Image(systemName: model.copied ? "checkmark" : "doc.on.doc") }
                    .disabled(model.output.isEmpty || model.busy).accessibilityLabel("Copy text")
                Button { model.clear() } label: { Image(systemName: "trash") }
                    .disabled(model.output.isEmpty || model.busy).accessibilityLabel("Clear text")
            }.padding(16).frame(minHeight: 52)
            Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
            ZStack(alignment: .topLeading) {
                if model.output.isEmpty {
                    Text(model.phase == .recording ? "Speak naturally. Your words appear after you stop." : "Your words, a little clearer.\nTap the microphone to begin.")
                        .font(.system(size: 19)).foregroundStyle(Palette.muted.opacity(0.7))
                        .padding(.horizontal, 18).padding(.top, 20).allowsHitTesting(false)
                }
                TextEditor(text: Binding(get: { model.output }, set: { model.editOutput($0) }))
                    .font(.system(size: 19)).lineSpacing(7).scrollContentBackground(.hidden)
                    .padding(12).disabled(model.busy).focused($editing)
                    .accessibilityLabel("Note text")
            }.frame(maxHeight: .infinity)
        }
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.white.opacity(0.06)))
    }
    private var recorder: some View {
        VStack(spacing: 14) {
            if model.keyboardSessionActive {
                HStack(spacing: 7) {
                    Circle().fill(.orange).frame(width: 6, height: 6)
                    Text("Keyboard session active").font(.caption)
                    Spacer()
                    Button("End") { model.endKeyboardSession() }.font(.caption.weight(.semibold))
                }.foregroundStyle(Palette.muted)
            }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(model.phase == .recording ? formatDuration(model.duration) : model.phase == .processing ? "Working locally" : "One tap. Just talk.")
                        .font(.caption.weight(.medium))
                    if model.phase == .recording {
                        GeometryReader { proxy in
                            Capsule().fill(Palette.accent).frame(width: max(4, proxy.size.width * CGFloat(model.level)))
                        }.frame(height: 3).frame(maxWidth: 100).background(Color.white.opacity(0.07), in: Capsule())
                    } else { Text(model.phase == .processing ? model.message : "Thai, English, or both.").font(.caption2).foregroundStyle(Palette.muted) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    editing = false
                    if model.phase == .recording { model.stopRecording() }
                    else { Task { await model.startRecording() } }
                } label: {
                    ZStack {
                        Circle().fill(model.phase == .recording ? Color(red: 0.85, green: 0.42, blue: 0.51) : Palette.accent)
                        if model.phase == .processing { ProgressView().tint(Palette.background).scaleEffect(1.4) }
                        else { Image(systemName: model.phase == .recording ? "stop.fill" : "mic.fill").font(.system(size: 27)).foregroundStyle(Palette.background) }
                    }.frame(width: 76, height: 76)
                }.disabled(model.phase == .processing || !model.modelsReady)
                    .accessibilityLabel(model.phase == .recording ? "Stop recording" : "Start recording")
                VStack {
                    if model.busy { Button("Cancel") { model.cancel() }.font(.caption).foregroundStyle(Palette.muted) }
                    else { Image(systemName: "lock.shield").font(.title3).foregroundStyle(Palette.muted.opacity(0.6)) }
                }.frame(maxWidth: .infinity, alignment: .trailing)
            }
        }.padding(.horizontal, 8).padding(.vertical, 4)
    }
}
func formatDuration(_ seconds: TimeInterval) -> String { String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60) }
