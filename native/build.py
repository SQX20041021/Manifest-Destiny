"""Build script for the C++20 Manifest Destiny native simulation GDExtension."""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NATIVE_DIR = Path(__file__).resolve().parent
BIN_DIR = ROOT / "bin"
OUT_DLL = BIN_DIR / "libmanifest_sim.windows.x86_64.dll"

SOURCES = [
    NATIVE_DIR / "src" / "sim_kernel.cpp",
]


def build() -> int:
    compiler = shutil.which("g++")
    if not compiler:
        print("[native/build] ERROR: g++ not found in PATH.", file=sys.stderr)
        return 1

    BIN_DIR.mkdir(parents=True, exist_ok=True)
    cmd = [
        compiler,
        "-std=c++20",
        "-O3",
        "-shared",
        "-fPIC",
        "-DNDEBUG",
        "-Wall",
        "-Wextra",
        "-Wno-unused-parameter",
        "-I",
        str(NATIVE_DIR / "include"),
        "-I",
        str(NATIVE_DIR / "src"),
        *[str(s) for s in SOURCES],
        "-o",
        str(OUT_DLL),
        "-static",
        "-static-libgcc",
        "-static-libstdc++",
    ]
    print("[native/build] Running:", " ".join(cmd))
    proc = subprocess.run(cmd, cwd=str(ROOT), check=False)
    if proc.returncode != 0:
        print(f"[native/build] Compile failed with exit code {proc.returncode}", file=sys.stderr)
        return proc.returncode

    size_kb = OUT_DLL.stat().st_size / 1024.0
    print(f"[native/build] Built {OUT_DLL} ({size_kb:.1f} KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(build())
