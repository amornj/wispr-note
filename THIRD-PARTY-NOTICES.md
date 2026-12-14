# Third-party notices

- **OpenThai 2.1 ASR Offline**, by iApp Technology, launched with AIEAT. Source checkpoint `iapp/OpenThai2.1-ASR-Offline-20261212`, revision and source SHA-256 in `models.lock.json`. We convert its actual checkpoint to whisper.cpp FP16 then Q8_0. Runtime uses Thai transcription, greedy decoding, a 16-token repetition guard, and quiet-boundary chunking. OpenThai Community License 1.1 applies to the model and this conversion. Original LICENSE, NOTICE and model card are copied into the app. Not endorsed by iApp, AIEAT or OpenAI. See https://huggingface.co/iapp/OpenThai2.1-ASR-Offline-20261212.
- **ChindaMT 0.8B**, by iApp Technology, based on Qwen3.5-0.8B; Apache License 2.0. GGUF Q4_K_M quantization by mradermacher. Exact quantized artifact is pinned by revision and SHA-256. See https://huggingface.co/iapp/ChindaMT-0.8B and https://huggingface.co/mradermacher/ChindaMT-0.8B-GGUF.
- **whisper.cpp**, MIT. https://github.com/ggml-org/whisper.cpp. Its conversion script informs our tensor mapping and ggml file layout. Includes GGML and its applicable third-party notices.
- **llama.cpp** (Chinda-compatible unslothai fork), MIT. https://github.com/unslothai/llama.cpp. Includes GGML and its applicable third-party notices.
- **OpenAI Whisper** mel filter assets, MIT. https://github.com/openai/whisper. No original OpenAI ASR checkpoint is used as a substitute.
- **NumPy**, BSD-3-Clause, used at build time only. https://numpy.org.

The complete upstream model/runtime notices are included by the bootstrap process in `WisprNote/Resources/Licenses`, accessible in the app's Settings. The app source license does not change model licenses.

