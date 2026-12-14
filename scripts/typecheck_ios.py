#!/usr/bin/env python3
"""Check both Swift targets against the iPhone SDK before compiling native libraries."""
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1]
sdk = subprocess.check_output(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"], text=True).strip()
base = ["xcrun", "swiftc", "-typecheck", "-swift-version", "5", "-target", "arm64-apple-ios17.0", "-sdk", sdk]
shared = sorted((root/"Shared").glob("*.swift"))
app = shared + sorted((root/"Core").glob("*.swift")) + sorted((root/"WisprNote").rglob("*.swift"))
subprocess.run(base + ["-module-name", "WisprNote", "-import-objc-header", str(root/"WisprNote/BridgingHeader.h"),
    "-Xcc", "-I"+str(root/"Native/Speech"), "-Xcc", "-I"+str(root/"Native/Translation")] + list(map(str, app)), check=True)
keyboard = shared + sorted((root/"WisprKeyboard").glob("*.swift"))
subprocess.run(base + ["-module-name", "WisprKeyboard", "-application-extension"] + list(map(str, keyboard)), check=True)
print("Both Swift targets passed iPhone SDK type checking.")
