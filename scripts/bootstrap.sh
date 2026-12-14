#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Install full Xcode, open it once, then run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer" >&2
  exit 1
fi
if ! command -v cmake >/dev/null; then
  echo "Install CMake with: brew install cmake" >&2
  exit 1
fi
PYTHON="${PYTHON:-python3}"
if [ ! -x .venv/bin/python ]; then "$PYTHON" -m venv .venv; fi
.venv/bin/python -m pip install --disable-pip-version-check 'numpy==2.2.6'
.venv/bin/python scripts/bootstrap.py "$@"

