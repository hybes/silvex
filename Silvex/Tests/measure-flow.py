#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Time Smart and Fast on WinMac's synthetic frame-generation test. No game or Wine."""
import hashlib
import math
import os
from pathlib import Path
from statistics import median, quantiles
import subprocess
import sys
import tarfile
import tempfile

# The test compiles code from the archive. Only accept the reviewed Silvex 1.2.3 engine.
ENGINE_SHA256 = "c1bca382eeb6fefe0105ede4b92e0100f9985320f4a14bb3b09dfc8fce501d31"


def read_fixture(archive, root):
    wanted = {"tools/macos/tests/fg-settle.sh", "tools/metal/fg-projection/projected.h",
              "tools/metal/bridge/fg-settle.h", "tools/metal/bridge/fg-settle-source.h",
              "tools/metal/bridge/mtl4-fx.h"}
    with archive.open("rb") as source:
        digest = hashlib.sha256()
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
        if digest.hexdigest() != ENGINE_SHA256:
            sys.exit("Expected Engine.tar.xz from Silvex 1.2.3 (WinMac 1.3-6).")
        source.seek(0)
        with tarfile.open(fileobj=source, mode="r|xz") as tar:
            for member in tar:
                name = member.name.removeprefix("./")
                if member.isfile() and name in wanted:
                    dest = root / name
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    dest.write_bytes(tar.extractfile(member).read())
                    wanted.remove(name)
                    if not wanted:
                        break
    if wanted:
        sys.exit("Missing engine test files: " + ", ".join(sorted(wanted)))


def build(root):
    # Use the same encoder and checks for motion, the HUD and scene cuts as fg-settle.sh.
    bridge = (root / "tools/metal/bridge/mtl4-fx.h").read_text()
    start = bridge.index("static BOOL fg_project_encode_mtl4(")
    (root / "encode.h").write_text(bridge[start:bridge.index("\n}", start) + 2] + "\n")
    test = (root / "tools/macos/tests/fg-settle.sh").read_text()
    step = test.split("<<'STEP'\n", 1)[1].split("\nSTEP\n", 1)[0]
    # Use Smooth 1080 instead of the fixture's exact 2:1 upscaling. Motion is in render pixels.
    step = step.replace("W = 640, H = 360, OW = 1280, OH = 720", "W = 864, H = 480, OW = 1920, OH = 1080")
    step = step.replace("2 * x ", "x * OW / W ").replace("2 * y ", "y * OH / H ")
    step = step.replace("-STEP / 2.0f", "-1.0f * STEP * W / OW")
    # Submit a warm-up frame and a measured frame per pair. Read back only after the last pair.
    step = step.replace("static void go(", "static double gpu_ms;\nstatic void go(")
    step = step.replace("bad = fb.error;", "bad = fb.error; gpu_ms = (fb.GPUEndTime - fb.GPUStartTime) * 1000;")
    step = step.replace("for (int part = 0; part < 3; part++) {",
                        "for (int pair = -20; pair < 100; pair++) for (int part = 0; part < (pair == 99 ? 3 : 2); part++) {")
    step = step.replace("            go(q, cb, done);", r'''            go(q, cb, done);
            if (part == 1 && pair >= 0) printf("sample %.6f\n", gpu_ms);''')
    (root / "step.m").write_text(step)
    subprocess.run(["/usr/bin/clang", "-O2", "-fobjc-arc", "-mmacosx-version-min=26.0", "-I.",
                    "-framework", "Foundation", "-framework", "Metal", "step.m", "-o", "step"],
                   cwd=root, check=True)


def measure(root):
    times = {"2": [], "4": []}
    # Alternate the order so each mode runs first and last in a group.
    for divisor in "24422442":
        env = dict(os.environ, WINMAC_METALFX_FG_SETTLE="1", WINMAC_METALFX_FG_FLOW_DIV=divisor)
        output = subprocess.check_output(["./step"], cwd=root, env=env, text=True)
        rows = [float(line.split()[1]) for line in output.splitlines() if line.startswith("sample ")]
        if len(rows) != 100 or not all(math.isfinite(t) and t > 0 for t in rows):
            sys.exit("Missing GPU timestamps. This test requires Metal 4.")
        times[divisor].extend(rows)
    print("Smooth 1080 synthetic frame generation only, GPU milliseconds per generated frame")
    for label, samples in (("Smart", times["2"]), ("Fast", times["4"])):
        print(f"{label} ({len(samples)} samples)   median {median(samples):.3f}   p95 {quantiles(samples, n=20)[-1]:.3f}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python3 measure-flow.py /path/to/Engine.tar.xz")
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        read_fixture(Path(sys.argv[1]), root)
        build(root)
        measure(root)
