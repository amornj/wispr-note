import XCTest
@testable import WisprNoteCore

final class CoreTests: XCTestCase {
    func temporary() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }
    func testCommandsRejectExpiredOrDifferentSessions() throws {
        let now = Date()
        let state = BridgeState(sessionID: UUID(), phase: .ready, heartbeat: now, expiresAt: now.addingTimeInterval(300))
        var command = BridgeCommand(sessionID: state.sessionID!, requestID: UUID(), action: .start)
        XCTAssertTrue(command.isValid(for: state, at: now))
        XCTAssertFalse(command.isValid(for: state, at: now.addingTimeInterval(11)))
        command.sessionID = UUID()
        XCTAssertFalse(command.isValid(for: state, at: now))
    }
    func testTwoBridgeInstancesExchangeUnicodeWithoutOverwritingState() throws {
        let root = try temporary()
        let app = try BridgeStore(directory: root)
        let keyboard = try BridgeStore(directory: root)
        let id = UUID()
        let state = BridgeState(sessionID: UUID(), phase: .ready, heartbeat: Date(), expiresAt: Date().addingTimeInterval(60))
        try app.publish(state)
        try keyboard.send(BridgeCommand(sessionID: state.sessionID!, requestID: id, action: .start))
        try app.publish(BridgeResult(requestID: id, text: "นัด meeting พรุ่งนี้ 10 โมง"))
        XCTAssertEqual(app.command()?.requestID, id)
        XCTAssertEqual(keyboard.result()?.text, "นัด meeting พรุ่งนี้ 10 โมง")
        XCTAssertEqual(keyboard.state().sessionID, state.sessionID)
        try keyboard.acknowledge(id)
        XCTAssertEqual(app.acknowledgment()?.requestID, id)
    }
    func testNotesRoundTripAndCorruptionDoesNotDisappear() throws {
        let root = try temporary()
        let repository = try NoteRepository(directory: root)
        let note = Note(transcript: "วันนี้ review project", translation: "Review the project today.")
        try repository.save([note])
        XCTAssertEqual(try repository.load(), [note])
        try Data("broken".utf8).write(to: root.appendingPathComponent("notes.json"))
        XCTAssertThrowsError(try repository.load())
    }
    func testChunkerCoversEverySampleAndBoundsModelInput() {
        let samples = [Float](repeating: 0.01, count: 75 * 16_000 + 17)
        let ranges = AudioChunker.ranges(samples: samples)
        XCTAssertEqual(ranges.first?.lowerBound, 0)
        XCTAssertEqual(ranges.last?.upperBound, samples.count)
        XCTAssertEqual(ranges.reduce(0) { $0 + $1.count }, samples.count)
        for range in ranges { XCTAssertLessThanOrEqual(range.count, 28 * 16_000) }
        for pair in zip(ranges, ranges.dropFirst()) { XCTAssertEqual(pair.0.upperBound, pair.1.lowerBound) }
        XCTAssertTrue(AudioChunker.ranges(samples: []).isEmpty)
    }
    func testResultsExpireSoOldDictationCannotBeInsertedLater() {
        let result = BridgeResult(requestID: UUID(), text: "old", createdAt: Date().addingTimeInterval(-601))
        XCTAssertFalse(result.isFresh())
    }
}
