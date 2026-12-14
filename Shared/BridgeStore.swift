import Foundation

/// Each process owns separate files: app writes state/result; keyboard writes command/ack.
/// Atomic replacement prevents either process from seeing partially written JSON.
final class BridgeStore {
    let directory: URL
    init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    #if os(iOS)
    static func live(bundle: Bundle = .main) throws -> BridgeStore {
        guard let group = bundle.object(forInfoDictionaryKey: "WNAppGroup") as? String,
              let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw WisprError.message("App Group unavailable. Select the same signing team and App Group for both targets in Xcode.")
        }
        return try BridgeStore(directory: root.appendingPathComponent("Dictation", isDirectory: true))
    }
    #endif

    private func write<T: Encodable>(_ value: T, name: String) throws {
        let data = try JSONEncoder().encode(value)
        #if os(iOS)
        try data.write(to: directory.appendingPathComponent(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: directory.appendingPathComponent(name), options: .atomic)
        #endif
    }
    private func read<T: Decodable>(_ type: T.Type, name: String) -> T? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    func state() -> BridgeState { read(BridgeState.self, name: "state.json") ?? BridgeState() }
    func publish(_ value: BridgeState) throws { try write(value, name: "state.json") }
    func command() -> BridgeCommand? { read(BridgeCommand.self, name: "command.json") }
    func send(_ value: BridgeCommand) throws { try write(value, name: "command.json") }
    func result() -> BridgeResult? { read(BridgeResult.self, name: "result.json") }
    func publish(_ value: BridgeResult) throws { try write(value, name: "result.json") }
    func acknowledgment() -> BridgeAcknowledgment? { read(BridgeAcknowledgment.self, name: "ack.json") }
    func acknowledge(_ id: UUID) throws { try write(BridgeAcknowledgment(requestID: id), name: "ack.json") }
    func removeResult() throws {
        let url = directory.appendingPathComponent("result.json")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}

