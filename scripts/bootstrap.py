#!/usr/bin/env python3
"""Build the pinned native runtimes and optional bundled models on an Apple Silicon Mac."""
import argparse
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
LOCK = json.loads((ROOT / "models.lock.json").read_text(encoding="utf-8"))

def run(*args):
    print("+", " ".join(map(str, args)), flush=True)
    subprocess.run(list(map(str, args)), cwd=ROOT, check=True)

def sources():
    for runtime in LOCK["runtimes"].values():
        path = ROOT / "Vendor" / runtime["directory"]
        if not path.exists(): run("git", "clone", "--filter=blob:none", runtime["url"], path)
        dirty = subprocess.check_output(["git", "-C", str(path), "status", "--porcelain"], text=True)
        if dirty.strip(): raise RuntimeError("Refusing to replace modified runtime source: " + str(path))
        run("git", "-C", path, "fetch", "--depth=1", "origin", runtime["revision"])
        run("git", "-C", path, "checkout", "--detach", runtime["revision"])
        actual = subprocess.check_output(["git", "-C", str(path), "rev-parse", "HEAD"], text=True).strip()
        if actual != runtime["revision"]: raise RuntimeError("Runtime revision mismatch")

def native():
    if platform.system() != "Darwin": raise RuntimeError("Building iPhone frameworks requires macOS and full Xcode.")
    run("xcodebuild", "-version")
    libraries = ROOT / "Libraries"; libraries.mkdir(exist_ok=True)
    for component, key, name in [("Speech", "speech", "WNSpeech"), ("Translation", "translation", "WNTranslation")]:
        frameworks = []
        for sdk in ("iphoneos", "iphonesimulator"):
            build = ROOT / ".build/native" / f"{name}-{sdk}"
            run("cmake", "-S", ROOT / "Native" / component, "-B", build,
                "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_SYSTEM_NAME=iOS", "-DCMAKE_OSX_ARCHITECTURES=arm64",
                f"-DCMAKE_OSX_SYSROOT={sdk}", "-DCMAKE_OSX_DEPLOYMENT_TARGET=17.0",
                "-DCMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED=NO", "-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY",
                f'-DWN_VENDOR={ROOT / "Vendor" / LOCK["runtimes"][key]["directory"]}')
            run("cmake", "--build", build, "--config", "Release", "--target", name, "-j", "4")
            matches = list(build.rglob(name + ".framework"))
            if len(matches) != 1: raise RuntimeError(f"Expected one {name} framework, found {matches}")
            frameworks.append(matches[0])
        output = libraries / (name + ".xcframework")
        if output.exists():
            # Explicit checked target under Libraries only; never remove user-selected paths.
            if output.resolve().parent != libraries.resolve(): raise RuntimeError("Invalid framework output path")
            shutil.rmtree(output)
        run("xcodebuild", "-create-xcframework", "-framework", frameworks[0], "-framework", frameworks[1], "-output", output)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skip-models", action="store_true", help="Build UI/native code only; inference remains disabled until model preparation.")
    parser.add_argument("--sources-only", action="store_true")
    args = parser.parse_args()
    sources()
    if args.sources_only: sys.exit(0)
    native()
    if not args.skip_models: run(sys.executable, ROOT / "scripts/models.py", "prepare")
    run(sys.executable, ROOT / "scripts/generate_project.py")
    print("Open WisprNote.xcodeproj, select your signing team on both targets, and run on your iPhone.")

