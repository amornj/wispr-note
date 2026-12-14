This directory is copied into the **main app bundle** as `Models/`.

Run `scripts/bootstrap.sh` once on the Mac to create the exact pinned assets:

- `openthai-2.1-offline-q8_0.bin` — actual OpenThai 2.1 Offline checkpoint converted to whisper.cpp Q8_0.
- `ChindaMT-0.8B.Q4_K_M.gguf` — the same checksum-pinned translator used by Local TH-EN.
- `manifest.json` — source identity, conversion settings and hashes.

Weights are intentionally excluded from Git. The Xcode build **fails** if real assets are missing or hashes differ; no runtime download or alternate recognizer is used. See `scripts/models.py` and `models.lock.json`.

