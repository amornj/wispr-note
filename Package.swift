// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "WisprNoteCore", platforms: [.macOS(.v13)], products: [], targets: [
    .target(name: "WisprNoteCore", path: ".", sources: ["Shared/Models.swift", "Shared/BridgeStore.swift", "Core/NoteRepository.swift", "Core/AudioChunker.swift"]),
    .testTarget(name: "WisprNoteCoreTests", dependencies: ["WisprNoteCore"], path: "Tests/Core")
])

