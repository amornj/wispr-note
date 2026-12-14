import AVFoundation
import Foundation

final class AudioCapture {
    static let maximumSeconds = 300
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var samples: [Float] = []
    private var capturing = false
    private var meteredAt = Date.distantPast
    var onMeter: ((Float, TimeInterval) -> Void)?
    var onLimit: (() -> Void)?
    private(set) var isRunning = false

    @MainActor func startEngine() async throws {
        guard !isRunning else { return }
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else { throw WisprError.message("Allow Microphone access for Wispr Note in iPhone Settings.") }
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement,
                                options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers])
        try session.setPreferredSampleRate(48_000)
        try session.setActive(true)
        let input = engine.inputNode
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0,
              let destination = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: source, to: destination) else {
            throw WisprError.message("The microphone's audio format is unavailable.")
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: source) { [weak self] buffer, _ in
            guard let self else { return }
            let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * 16_000 / source.sampleRate)) + 64
            guard let output = AVAudioPCMBuffer(pcmFormat: destination, frameCapacity: capacity) else { return }
            var consumed = false
            var error: NSError?
            converter.convert(to: output, error: &error) { _, status in
                if consumed { status.pointee = .noDataNow; return nil }
                consumed = true; status.pointee = .haveData; return buffer
            }
            guard error == nil, let data = output.floatChannelData?[0], output.frameLength > 0 else { return }
            let count = Int(output.frameLength)
            var energy: Float = 0
            for i in 0..<count { energy += data[i] * data[i] }
            let level = min(1, sqrt(energy / Float(count)) * 10)
            self.lock.lock()
            var limit = false
            if self.capturing {
                let available = Self.maximumSeconds * 16_000 - self.samples.count
                self.samples.append(contentsOf: UnsafeBufferPointer(start: data, count: min(count, max(0, available))))
                if self.samples.count >= Self.maximumSeconds * 16_000 { self.capturing = false; limit = true }
            }
            let duration = Double(self.samples.count) / 16_000
            let meter = Date().timeIntervalSince(self.meteredAt) > 0.1
            if meter { self.meteredAt = Date() }
            self.lock.unlock()
            if meter { DispatchQueue.main.async { [weak self] in self?.onMeter?(level, duration) } }
            if limit { DispatchQueue.main.async { [weak self] in self?.onLimit?() } }
        }
        do { engine.prepare(); try engine.start(); isRunning = true }
        catch { input.removeTap(onBus: 0); try? session.setActive(false); throw error }
    }
    func begin() {
        lock.lock(); defer { lock.unlock() }
        samples.removeAll(keepingCapacity: true); capturing = true
    }
    func finish() -> [Float] {
        lock.lock(); defer { lock.unlock() }
        capturing = false
        let result = samples
        samples = []
        return result
    }
    @MainActor func stopEngine() {
        if isRunning { engine.stop(); engine.inputNode.removeTap(onBus: 0) }
        isRunning = false
        lock.lock(); capturing = false; samples = []; lock.unlock()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
