`scripts/bootstrap.sh` builds WNSpeech.xcframework and WNTranslation.xcframework here for iPhone and Apple Silicon Simulator.

They are separate dynamic frameworks with only their WN C API exported. This isolates the two upstream GGML implementations and avoids duplicate symbols. Both use CPU/Accelerate so the app can process keyboard dictation while background audio is active. No inference code or model weights are linked into the keyboard extension.
