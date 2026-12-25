#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build Silvex with WinMac v0.1.16 and the optional M5 Air bridge.

Pass the original Silvex 1.3-8 archive and an unused output directory.
--winmac can point at a local checkout containing the pinned upstream commit.
Requires the WinMac Rust and MinGW cross-build tools plus the macOS SDK.
"""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
STOCK = "a6c03d8d5558a4d506244ead9a6fc49260d67e608e2aa714a3340abb4c419bcb"
VERSION = "1.3-8-air1"
WINMAC = "7f643b48d71366e11519baeffdcefd0818aacac5"
UPDATE = ("winmac-0.1.16.files", "winmac-0.1.16.patch")
PATCHES = ("heap-hints.patch", "submit-hot-path.patch", "mfx-finish-quad.patch", "display-sync.patch")


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1048576), b""):
            h.update(block)
    return h.hexdigest()


def upgrade(root, checkout, products):
    # The verified archive provides Wine, licences and Silvex's own input, UI
    # and graphics extensions. Import unmodified upstream files by commit,
    # then apply only the overlapping edits to the stock Silvex sources.
    if checkout is None:
        checkout = products / "upstream"
        subprocess.run(["git", "clone", "--depth=1", "--branch", "v0.1.16", "--no-checkout",
                        "https://github.com/sahib453/WinMac.git", checkout], check=True)
    names = (HERE / UPDATE[0]).read_text().splitlines()
    sources = subprocess.check_output(["git", "-C", checkout, "archive", WINMAC, "--", *names])
    subprocess.run(["/usr/bin/tar", "-xf", "-"], input=sources, cwd=root, check=True)
    subprocess.run(["/usr/bin/patch", "-f", "-F0", "-p1", "-i", HERE / UPDATE[1]], cwd=root, check=True)
    target = root / "target"
    stamp = subprocess.check_output(["/bin/zsh", "-f", "tools/macos/build-crossover-wine.sh", "--stamp"], cwd=root)
    if stamp.strip() != (target / "wine-cx/.winmac-patches").read_bytes().strip():
        raise SystemExit("This release needs another Wine build.")
    windows = "x86_64-pc-windows-gnullvm"
    for options in (["--target", windows], []):
        subprocess.run(["cargo", "build", "--locked", "--release", "-p", "winmac",
                        "--target-dir", products, *options], check=True, cwd=root)
    subprocess.run(["/bin/sh", "tools/macos/metal-bridge.sh", products / "metal",
                    "/opt/homebrew/bin/x86_64-w64-mingw32-gcc"], check=True, cwd=root)
    # Only replace the two launchers and the original bridge components.
    # No frameworks, Cargo intermediates, cache files or local Wine prefix.
    binaries = [target / "release/winmac", target / windows / "release/winmac.exe"]
    binaries.extend(p for p in (target / "metal").rglob("*") if p.is_file())
    for dest in binaries:
        shutil.copyfile(products / dest.relative_to(target), dest)
        if dest.suffix in (".exe", ".dll"):
            subprocess.run(["/opt/homebrew/bin/x86_64-w64-mingw32-strip", "--strip-debug", dest], check=True)
        data = dest.read_bytes()
        native = data.startswith(b"\xcf\xfa\xed\xfe")
        if native:
            subprocess.run(["/usr/bin/strip", "-S", dest], check=True)
            if dest.suffix == ".dylib":
                subprocess.run(["install_name_tool", "-id", "@rpath/" + dest.name, dest], check=True)
            data = dest.read_bytes()
        # Match pack.py: keep string offsets stable when dropping local paths.
        for location in (root, products, Path.home()):
            value = os.fsencode(location)
            data = data.replace(value, b"_" * len(value))
        dest.write_bytes(data)
        if native:
            subprocess.run(["codesign", "--force", "--sign", "-", dest], check=True)
            subprocess.run(["codesign", "--verify", "--strict", dest], check=True)
    if subprocess.check_output([target / "release/winmac", "--version"], cwd=root).strip() != b"winmac 0.1.16":
        raise SystemExit("Unexpected WinMac version.")
    for directory in ("apps", "tools", "crates", "target"):
        for f in (root / directory).rglob("*"):
            if f.is_file() and not f.is_symlink():
                when = 1767225600 if directory == "target" else 1767139200
                os.utime(f, (when, when))


def build(archive, out, run_tests, checkout):
    if digest(archive) != STOCK:
        raise SystemExit("Expected the unmodified Silvex 1.3-8 engine archive.")
    out.mkdir(parents=True, exist_ok=False)
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        root = Path(tmp)
        def run(*args, **kwargs):
            subprocess.run(args, cwd=root, check=True, **kwargs)

        run("/usr/bin/tar", "-xJf", archive)
        with tempfile.TemporaryDirectory(dir=out) as tmp_products:
            upgrade(root, checkout, Path(tmp_products))
        # Keep the ordinary bridge alongside the opt-in Air variant.
        work = root / "air-build"
        shutil.copytree(root / "tools", work / "tools")
        air = root / "target/metal-air1"
        shutil.copytree(root / "target/metal", air)
        for name in PATCHES:
            with (HERE / name).open("rb") as patch:
                run("/usr/bin/patch", "-f", "-F0", "-p1", "-d", work, stdin=patch)
            shutil.copyfile(HERE / name, air / name)
        for name in UPDATE:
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
            for name in ("mtl4-cmd.sh", "mtl4-fx.sh", "mfx-finish.sh", "present-in-turn.sh", "fg-spacing.sh",
                         "fg-settle.sh", "fg-multi.sh", "shader-clean-default.sh"):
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
    parser.add_argument("--winmac", type=Path, help="Existing WinMac Git checkout")
    args = parser.parse_args()
    build(args.archive.resolve(), args.output.resolve(), args.test, args.winmac)
