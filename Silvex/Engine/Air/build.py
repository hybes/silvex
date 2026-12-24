#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build the optional M5 Air bridge from a stock Silvex engine, never a live install."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
STOCK = "c1bca382eeb6fefe0105ede4b92e0100f9985320f4a14bb3b09dfc8fce501d31"
VERSION = "1.3-6-air1"
PATCHES = ("heap-hints.patch", "submit-hot-path.patch", "mfx-finish-quad.patch", "display-sync.patch")


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1048576), b""):
            h.update(block)
    return h.hexdigest()


def build(archive, out, run_tests):
    if digest(archive) != STOCK:
        raise SystemExit("Expected the unmodified Silvex 1.3-6 engine archive.")
    out.mkdir(parents=True, exist_ok=False)
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        root = Path(tmp)
        def run(*args, **kwargs):
            subprocess.run(args, cwd=root, check=True, **kwargs)

        run("/usr/bin/tar", "-xJf", archive)
        # Keep all stock sources and binaries. Build in a disposable copy and
        # include only the changes and their build recipe beside the new bridge.
        work = root / "air-build"
        shutil.copytree(root / "tools", work / "tools")
        air = root / "target/metal-air1"
        shutil.copytree(root / "target/metal", air)
        for name in PATCHES:
            with (HERE / name).open("rb") as patch:
                run("/usr/bin/patch", "-f", "-F0", "-p1", "-d", work, stdin=patch)
            shutil.copyfile(HERE / name, air / name)
        shutil.copyfile(__file__, air / "build.py")
        # The Windows stub is unchanged. Only the two native libraries differ.
        run("/usr/bin/env", "WINMAC_BRIDGE_ARCH=x86_64", "WINMAC_BUILD_FSR4=0",
            "/bin/sh", work / "tools/macos/metal-bridge.sh", work / "metal", "none")
        for name in ("x86_64-unix/winmac_metal.so", "arm64-unix/winmac_metal.dylib"):
            binary = air / name
            shutil.copyfile(work / "metal" / name, binary)
            run("/usr/bin/strip", "-S", binary)
            run("/usr/bin/codesign", "--force", "--sign", "-", binary)
            run("/usr/bin/codesign", "--verify", "--strict", binary)
        if run_tests:
            run("/bin/bash", HERE / "check.sh", "tools/macos/metal-bridge.sh",
                work / "tools/macos/metal-bridge.sh", "tools/metal/bridge")
            run("/bin/bash", HERE / "display-order.sh", work / "tools/metal/bridge/mtl4-fx.h")
            for name in ("mtl4-cmd.sh", "mtl4-fx.sh", "mfx-finish.sh", "present-in-turn.sh", "fg-spacing.sh"):
                run("/bin/sh", work / "tools/macos/tests" / name)
        shutil.rmtree(work)
        for path in air.rglob("*"):
            if path.is_file() and os.fsencode(Path.home()) in path.read_bytes():
                raise SystemExit(f"Build path in {path.name}")
            os.utime(path, (1767225600, 1767225600))

        files = [p for p in root.rglob("*") if p.is_symlink() or p.is_file()]
        size = sum(p.stat().st_size for p in files if not p.is_symlink())
        packed = out / "Engine.tar.xz"
        run("/usr/bin/tar", "--no-xattrs", "--no-mac-metadata", "--uid", "0", "--gid", "0",
            "--uname", "", "--gname", "", "--options", "xz:compression-level=6,xz:threads=0",
            "-cJf", packed, ".")
        (out / "Engine.txt").write_text(f"version={VERSION}\nmacos=26.4\nfiles={len(files)}\n"
                                        f"size={size}\nsha256={digest(packed)}\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, help="Original Engine.tar.xz")
    parser.add_argument("output", type=Path, help="New ENGINE_DIR for Silvex/build.sh")
    parser.add_argument("--test", action="store_true", help="Run the Metal regression tests before packing")
    args = parser.parse_args()
    build(args.archive.resolve(), args.output.resolve(), args.test)
