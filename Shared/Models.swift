import Foundation

enum TranslationDirection: String, Codable, CaseIterable, Identifiable {
    case thaiToEnglish, englishToThai
    var id: String { rawValue }
    var label: String { self == .thaiToEnglish ? "Thai → English" : "English → Thai" }
    var target: String { self == .thaiToEnglish ? "English" : "Thai" }
    var source: String { self == .thaiToEnglish ? "Thai" : "English" }
}

struct Note: Codable, Identifiable, Equatable {
    var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var transcript: String
    var translation: String?
    var direction: TranslationDirection?
    var duration: TimeInterval
    var fromKeyboard: Bool
    var title: String { String(transcript.split(separator: "\n").first.map(String.init)?.prefix(70) ?? "Note") }
    var displayText: String { translation ?? transcript }

    init(id: UUID = UUID(), transcript: String, translation: String? = nil,
         direction: TranslationDirection? = nil, duration: TimeInterval = 0,
         fromKeyboard: Bool = false, now: Date = Date()) {
        self.id = id; createdAt = now; updatedAt = now
        self.transcript = transcript; self.translation = translation
        self.direction = direction; self.duration = duration; self.fromKeyboard = fromKeyboard
    }
}

enum BridgePhase: String, Codable { case inactive, ready, recording, processing, failed }
struct BridgeState: Codable {
    var sessionID: UUID?
    var phase: BridgePhase = .inactive
    var heartbeat: Date = Date.distantPast
    var expiresAt: Date = Date.distantPast
    var requestID: UUID?
    var duration: TimeInterval = 0
    var level: Float = 0
    var message: String = "Open Wispr Note and start a keyboard session."
    func isAlive(at now: Date = Date()) -> Bool {
        sessionID != nil && now < expiresAt && now.timeIntervalSince(heartbeat) < 4
    }
}
struct BridgeCommand: Codable {
    enum Action: String, Codable { case start, stop, cancel }
    var id = UUID()
    var sessionID: UUID
    var requestID: UUID
    var action: Action
    var createdAt = Date()
    func isValid(for state: BridgeState, at now: Date = Date()) -> Bool {
        sessionID == state.sessionID && state.isAlive(at: now) &&
        now.timeIntervalSince(createdAt) >= -2 && now.timeIntervalSince(createdAt) < 10
    }
}
struct BridgeResult: Codable {
    var requestID: UUID
    var text: String
    var createdAt = Date()
    func isFresh(at now: Date = Date()) -> Bool {
        now.timeIntervalSince(createdAt) >= -2 && now.timeIntervalSince(createdAt) < 600
    }
}
struct BridgeAcknowledgment: Codable { var requestID: UUID }

enum WisprError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

