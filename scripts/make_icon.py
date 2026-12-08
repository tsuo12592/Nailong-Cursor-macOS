#!/usr/bin/env python3
"""Extract the 256x256 PNG frame from Cursors/Arrow.cur and build AppIcon.icns via sips + iconutil."""

import os
import shutil
import struct
import subprocess
import sys
import tempfile


def extract_largest_png(cur_path: str) -> bytes:
    with open(cur_path, "rb") as f:
        data = f.read()
    _, typ, count = struct.unpack_from("<HHH", data, 0)
    if typ not in (1, 2) or count <= 0:
        raise ValueError(f"Invalid CUR file: {cur_path}")

    best_w = -1
    best_payload = None
    for i in range(count):
        w, h, _, _, _, _, size, offset = struct.unpack_from("<BBBBHHII", data, 6 + i * 16)
        w = 256 if w == 0 else w
        payload = data[offset : offset + size]
        if payload[:4] == b"\x89PNG" and w > best_w:
            best_w = w
            best_payload = payload

    if best_payload is None:
        raise ValueError(f"No embedded PNG found in {cur_path}")
    return best_payload


def build_icns(cur_path: str, out_icns: str) -> None:
    png_bytes = extract_largest_png(cur_path)
    tmpdir = tempfile.mkdtemp(prefix="nailong_icon_")
    try:
        src_png = os.path.join(tmpdir, "source.png")
        with open(src_png, "wb") as f:
            f.write(png_bytes)

        iconset = os.path.join(tmpdir, "AppIcon.iconset")
        os.makedirs(iconset, exist_ok=True)

        sizes = [
            ("icon_16x16.png", 16),
            ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32),
            ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128),
            ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256),
            ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512),
            ("icon_512x512@2x.png", 1024),
        ]
        for filename, px in sizes:
            dst = os.path.join(iconset, filename)
            subprocess.run(
                ["sips", "-z", str(px), str(px), src_png, "--out", dst],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )

        os.makedirs(os.path.dirname(os.path.abspath(out_icns)), exist_ok=True)
        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", out_icns], check=True)
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <Arrow.cur> <output.icns>", file=sys.stderr)
        sys.exit(1)
    build_icns(sys.argv[1], sys.argv[2])
