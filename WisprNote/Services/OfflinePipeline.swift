import Foundation

actor OfflinePipeline {
    static let shared = OfflinePipeline()
    nonisolated static func cancel() { wn_speech_cancel(); wn_translation_cancel() }
    private func model(_ name: String) throws -> String {
        guard let url = Bundle.main.url(forResource: "Models", withExtension: nil)?.appendingPathComponent(name),
              FileManager.default.fileExists(atPath: url.path) else {
            throw WisprError.message("Bundled model missing. Run scripts/bootstrap.sh on your Mac, then rebuild the app.")
        }
        return url.path
    }
    func transcribe(_ samples: [Float]) throws -> String {
        try Task.checkCancellation()
        let path = try model("openthai-2.1-offline-q8_0.bin")
        guard let handle = wn_speech_open(path) else { throw WisprError.message(String(cString: wn_speech_error())) }
        defer { wn_speech_close(handle) }
        var text: [String] = []
        for range in AudioChunker.ranges(samples: samples) {
            try Task.checkCancellation()
            guard AudioChunker.hasSpeechEnergy(samples[range]) else { continue }
            var chunk = Array(samples[range])
            // Short utterances are padded with silence, never a second recognizer.
            if chunk.count < 16_000 { chunk += Array(repeating: 0, count: 16_000-chunk.count) }
            let value: String = try chunk.withUnsafeBufferPointer { buffer in
                guard let result = wn_speech_decode(handle, buffer.baseAddress, Int32(buffer.count)) else {
                    throw WisprError.message(String(cString: wn_speech_error()))
                }
                return String(cString: result).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if !value.isEmpty { text.append(value) }
        }
        try Task.checkCancellation()
        let result = text.joined(separator: " ")
        guard !result.isEmpty else { throw WisprError.message("No clear speech detected. Move closer to the microphone and try again.") }
        return result
    }
    func translate(_ text: String, direction: TranslationDirection) throws -> String {
        try Task.checkCancellation()
        guard let handle = wn_translation_open(try model("ChindaMT-0.8B.Q4_K_M.gguf")) else {
            throw WisprError.message(String(cString: wn_translation_error()))
        }
        defer { wn_translation_close(handle) }
        var remaining = text[...]
        var parts: [String] = []
        while !remaining.isEmpty {
            try Task.checkCancellation()
            var end = remaining.index(remaining.startIndex, offsetBy: 800, limitedBy: remaining.endIndex) ?? remaining.endIndex
            if end < remaining.endIndex {
                let tail = remaining[remaining.index(remaining.startIndex, offsetBy: 400)..<end]
                if let space = tail.lastIndex(where: { $0.isWhitespace || ".!?。".contains($0) }) { end = remaining.index(after: space) }
            }
            let chunk = String(remaining[..<end])
            guard let result = wn_translation_run(handle, chunk, direction == .thaiToEnglish ? 1 : 0) else {
                throw WisprError.message(String(cString: wn_translation_error()))
            }
            parts.append(String(cString: result).trimmingCharacters(in: .whitespacesAndNewlines))
            remaining = remaining[end...]
        }
        try Task.checkCancellation()
        return parts.joined(separator: "\n")
    }
}
