import AVFoundation
import Combine
import SwiftUI
import UIKit

@MainActor final class AppModel: ObservableObject {
    @Published var transcript = ""
    @Published var translation: String?
    @Published var showTranslation = false
    @Published var direction = TranslationDirection.thaiToEnglish
    @Published var notes: [Note] = []
    @Published var phase = BridgePhase.ready
    @Published var message = "Ready when you are"
    @Published var error: String?
    @Published var level: Float = 0
    @Published var duration: TimeInterval = 0
    @Published var savedID: UUID?
    @Published var sessionExpires: Date?
    @Published var copied = false
    @Published var deleted: [Note] = []
    @Published var modelsReady = false
    private let capture = AudioCapture()
    private var repository: NoteRepository?
    private var storageHealthy = true
    private var bridge: BridgeStore?
    private var bridgeError: String?
    private var keyboardFailure: String?
    private var sessionID: UUID?
    private var activeRequest: UUID?
    private var lastCommand: UUID?
    private var operation = UUID()
    private var job: Task<Void, Never>?
    private var timer: Timer?
    private var lastPublish = Date.distantPast
    private var closeAfterProcessing = false
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var observers: [NSObjectProtocol] = []

    var busy: Bool { phase == .recording || phase == .processing }
    var output: String { showTranslation ? (translation ?? transcript) : transcript }
    var keyboardSessionActive: Bool { sessionID != nil }
    var canSave: Bool { !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !busy }
    var currentIsSaved: Bool {
        guard let id = savedID, let note = notes.first(where: { $0.id == id }) else { return false }
        return note.transcript == transcript && note.translation == translation &&
            note.direction == (translation == nil ? nil : direction)
    }

    init() {
        do {
            let directory = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            repository = try NoteRepository(directory: directory)
            notes = try repository!.load()
        } catch { storageHealthy = false; self.error = "Saved notes could not be opened: \(error.localizedDescription)" }
        do { bridge = try BridgeStore.live() }
        catch { bridgeError = error.localizedDescription }
        modelsReady = ["openthai-2.1-offline-q8_0.bin", "ChindaMT-0.8B.Q4_K_M.gguf"].allSatisfy {
            guard let root = Bundle.main.url(forResource: "Models", withExtension: nil) else { return false }
            return FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path)
        }
        if !modelsReady { message = "Finish the Mac model setup before recording." }
        capture.onMeter = { [weak self] level, duration in
            guard let self else { return }
            self.level = self.phase == .recording ? level : 0
            if self.phase == .recording { self.duration = duration }
        }
        capture.onLimit = { [weak self] in self?.stopRecording() }
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.began.rawValue {
                Task { @MainActor in self?.interrupt("Microphone interrupted. Start a new session when you are ready.") }
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
            let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            guard raw == AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue ||
                  raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue ||
                  raw == AVAudioSession.RouteChangeReason.routeConfigurationChange.rawValue else { return }
            Task { @MainActor in
                if self?.capture.isRunning == true { self?.interrupt("Microphone changed. Start recording again.") }
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.interrupt("iPhone memory is low. Recording stopped; saved notes are safe.") }
        })
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        publish(force: true)
    }
    func startRecording(keyboardRequest: UUID? = nil) async {
        guard !busy else { return }
        guard modelsReady else { error = "Run scripts/bootstrap.sh on your Mac, then rebuild to bundle both models."; return }
        if keyboardRequest != nil && !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !currentIsSaved {
            saveCurrent()
            guard currentIsSaved else {
                let reason = "Save or copy your current note in Wispr Note before starting keyboard dictation."
                error = reason; keyboardFailure = reason; publish(force: true, failure: reason)
                return
            }
        }
        let id = UUID(); operation = id
        phase = .processing; message = "Starting microphone…"; error = nil; keyboardFailure = nil
        do {
            try await capture.startEngine()
            guard operation == id else { if sessionID == nil { capture.stopEngine() }; return }
            activeRequest = keyboardRequest
            if keyboardRequest != nil { showTranslation = false }
            savedID = nil; transcript = ""; translation = nil; copied = false; duration = 0
            capture.begin(); phase = .recording; message = "Listening…"; publish(force: true)
        } catch {
            guard operation == id else { return }
            phase = .ready; self.error = error.localizedDescription; message = "Microphone unavailable"
            if sessionID == nil { capture.stopEngine() }
            publish(force: true)
        }
    }
    func stopRecording() {
        guard phase == .recording else { return }
        let samples = capture.finish()
        duration = Double(samples.count) / 16_000
        phase = .processing; message = "Transcribing on your iPhone…"; level = 0
        let id = operation; let request = activeRequest; let seconds = duration
        // The live microphone session keeps background CPU inference eligible for keyboard dictation.
        // For ordinary notes, release it and use the system's finite background task allowance.
        if sessionID == nil {
            beginBackgroundTask()
            capture.stopEngine()
        }
        publish(force: true)
        job = Task {
            do {
                let result = try await OfflinePipeline.shared.transcribe(samples)
                guard operation == id, !Task.isCancelled else { return }
                transcript = result
                if let request {
                    try bridge?.publish(BridgeResult(requestID: request, text: result))
                    saveKeyboardNote(result, seconds: seconds)
                } else if showTranslation {
                    message = "Translating on your iPhone…"
                    translation = try await OfflinePipeline.shared.translate(result, direction: direction)
                }
                guard operation == id, !Task.isCancelled else { return }
                phase = .ready; message = "Ready when you are"; activeRequest = nil
                endBackgroundTask()
                if closeAfterProcessing { endKeyboardSession() }
                publish(force: true)
            } catch {
                guard operation == id else { return }
                phase = .ready; self.error = error.localizedDescription; message = "Please try again"
                if request != nil { keyboardFailure = error.localizedDescription }
                else if !transcript.isEmpty { showTranslation = false }
                endBackgroundTask()
                publish(force: true, failure: request != nil ? error.localizedDescription : nil)
                activeRequest = nil
                if closeAfterProcessing { endKeyboardSession() }
            }
        }
    }
    func cancel() {
        operation = UUID(); job?.cancel(); OfflinePipeline.cancel()
        keyboardFailure = nil
        _ = capture.finish(); duration = 0; level = 0; activeRequest = nil
        phase = .ready; message = "Cancelled"; endBackgroundTask()
        if sessionID == nil { capture.stopEngine() }
        if closeAfterProcessing { endKeyboardSession() }
        publish(force: true)
    }
    func translateCurrent() {
        guard !busy, !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let id = UUID(); operation = id; error = nil
        let source = transcript; let target = direction
        phase = .processing; message = "Translating on your iPhone…"; beginBackgroundTask()
        job = Task {
            do {
                let result = try await OfflinePipeline.shared.translate(source, direction: target)
                guard operation == id, !Task.isCancelled else { return }
                translation = result; showTranslation = true; phase = .ready; message = "Translation ready"
            } catch {
                guard operation == id else { return }
                self.error = error.localizedDescription; phase = .ready; showTranslation = false
            }
            endBackgroundTask()
        }
    }
    func selectOutput(translation: Bool) {
        guard !busy else { return }
        showTranslation = translation
        if translation && self.translation == nil && !transcript.isEmpty { translateCurrent() }
    }
    func changeDirection(_ value: TranslationDirection) {
        guard !busy else { return }
        direction = value; translation = nil
        if showTranslation && !transcript.isEmpty { translateCurrent() }
    }
    func editOutput(_ text: String) {
        guard !busy else { return }
        if showTranslation && translation != nil { translation = text }
        else { transcript = text; translation = nil }
        copied = false
    }
    func clear() {
        guard !busy else { return }
        transcript = ""; translation = nil; savedID = nil; copied = false; duration = 0
    }
    func copyOutput() { guard !output.isEmpty else { return }; UIPasteboard.general.string = output; copied = true }
    func saveCurrent() {
        guard canSave else { return }
        var next = notes
        if let id = savedID, let index = next.firstIndex(where: { $0.id == id }) {
            next[index].transcript = transcript; next[index].translation = translation
            next[index].direction = translation == nil ? nil : direction; next[index].updatedAt = Date()
        } else {
            let note = Note(transcript: transcript, translation: translation,
                            direction: translation == nil ? nil : direction, duration: duration)
            next.insert(note, at: 0)
            if persist(next) { savedID = note.id }; return
        }
        _ = persist(next)
    }
    private func saveKeyboardNote(_ text: String, seconds: TimeInterval) {
        let note = Note(transcript: text, duration: seconds, fromKeyboard: true)
        if persist([note] + notes) { savedID = note.id }
    }
    func updateNote(_ note: Note) {
        var next = notes
        guard let index = next.firstIndex(where: { $0.id == note.id }) else { return }
        next[index] = note; next[index].updatedAt = Date(); _ = persist(next)
    }
    func removeNotes(_ ids: Set<UUID>) {
        let removed = notes.filter { ids.contains($0.id) }
        if persist(notes.filter { !ids.contains($0.id) }) { deleted = removed }
    }
    func undoDelete() {
        let restored = (notes + deleted.filter { candidate in !notes.contains(where: { $0.id == candidate.id }) }).sorted { $0.createdAt > $1.createdAt }
        if persist(restored) { deleted = [] }
    }
    @discardableResult private func persist(_ values: [Note]) -> Bool {
        guard storageHealthy, let repository else { error = "Notes storage is unavailable. Copy your text before closing the app."; return false }
        do { try repository.save(values); notes = values; return true }
        catch { self.error = "Could not save notes: \(error.localizedDescription)"; return false }
    }
    func startKeyboardSession(minutes: Int) async {
        guard !busy else { return }
        guard modelsReady else { error = "The bundled models are missing. Complete the Mac setup and rebuild."; return }
        guard bridge != nil else { error = bridgeError; return }
        let id = UUID(); operation = id; phase = .processing; message = "Starting keyboard session…"
        do {
            try await capture.startEngine()
            guard operation == id else { if sessionID == nil { capture.stopEngine() }; return }
            sessionID = UUID(); sessionExpires = Date().addingTimeInterval(Double(minutes * 60))
            closeAfterProcessing = false; phase = .ready; message = "Keyboard session ready"; error = nil; keyboardFailure = nil
            publish(force: true)
        } catch { phase = .ready; self.error = error.localizedDescription; capture.stopEngine() }
    }
    func endKeyboardSession() {
        if busy { cancel() }
        sessionID = nil; sessionExpires = nil; closeAfterProcessing = false
        capture.stopEngine(); message = "Keyboard session ended"; publish(force: true)
    }
    private func interrupt(_ reason: String) {
        closeAfterProcessing = false; cancel(); sessionID = nil; sessionExpires = nil
        capture.stopEngine(); error = reason; publish(force: true, failure: reason)
    }
    private func tick() {
        guard sessionID != nil else { return }
        if let expiry = sessionExpires, Date() >= expiry {
            closeAfterProcessing = true
            if phase == .recording { stopRecording() }
            else if phase != .processing { endKeyboardSession(); return }
        }
        if let ack = bridge?.acknowledgment(), ack.requestID == bridge?.result()?.requestID { try? bridge?.removeResult() }
        if let result = bridge?.result(), !result.isFresh() { try? bridge?.removeResult() }
        if let command = bridge?.command(), command.id != lastCommand {
            lastCommand = command.id
            let state = currentBridgeState()
            if command.isValid(for: state) {
                switch command.action {
                case .start:
                    if !busy { Task { await startRecording(keyboardRequest: command.requestID) } }
                case .stop: if command.requestID == activeRequest { stopRecording() }
                case .cancel: if command.requestID == activeRequest { cancel() }
                }
            }
        }
        publish()
    }
    private func currentBridgeState() -> BridgeState {
        BridgeState(sessionID: sessionID, phase: sessionID == nil ? .inactive : (phase == .ready && keyboardFailure != nil ? .failed : phase),
                    heartbeat: Date(), expiresAt: sessionExpires ?? .distantPast,
                    requestID: activeRequest, duration: duration, level: level,
                    message: sessionID == nil ? "Open Wispr Note and start a keyboard session." : (keyboardFailure ?? message))
    }
    private func publish(force: Bool = false, failure: String? = nil) {
        guard force || Date().timeIntervalSince(lastPublish) > 0.5 else { return }
        var state = currentBridgeState()
        if let failure { state.phase = .failed; state.message = failure }
        do { try bridge?.publish(state); lastPublish = Date() }
        catch { self.error = "Keyboard communication failed: \(error.localizedDescription)" }
    }
    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Offline note") { [weak self] in
            Task { @MainActor in self?.interrupt("iOS paused processing. Keep Wispr Note open while transcribing a long note.") }
        }
    }
    private func endBackgroundTask() {
        if backgroundTask != .invalid { UIApplication.shared.endBackgroundTask(backgroundTask); backgroundTask = .invalid }
    }
}
