#!/usr/bin/env python3
"""Portable UV-gutter dilation + 64-color FASTOCTREE zero-dither texture quantizer.
Usage:
  python3 scripts/quantize_tripo_textures.py [assets_dir]
"""

import glob
import os
import sys
import numpy as np
from PIL import Image, ImageEnhance

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ASSETS = os.path.abspath(sys.argv[1]) if len(sys.argv) >= 2 else os.path.join(REPO_ROOT, "godot_project", "assets")


def dilate_uv_gutters(arr: np.ndarray, iters: int = 6) -> np.ndarray:
    out = arr.copy()
    for _ in range(iters):
        gutter = (out[:, :, 0].astype(np.int16) + out[:, :, 1].astype(np.int16) + out[:, :, 2].astype(np.int16)) <= 12
        if not np.any(gutter):
            break
        valid = ~gutter
        acc = np.zeros((out.shape[0], out.shape[1], 3), dtype=np.int32)
        cnt = np.zeros((out.shape[0], out.shape[1]), dtype=np.int32)
        for dy, dx in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
            sv = np.roll(np.roll(valid, dy, axis=0), dx, axis=1)
            sa = np.roll(np.roll(out, dy, axis=0), dx, axis=1)
            acc += sa * sv[:, :, None]
            cnt += sv
        fill = gutter & (cnt > 0)
        out[fill] = (acc[fill] // cnt[fill, None]).astype(np.uint8)
    return out


def main():
    for raw_p in sorted(glob.glob(os.path.join(ASSETS, "*_raw_tex.png"))):
        im = Image.open(raw_p).convert("RGB")
        if max(im.size) > 1024:
            im = im.resize((1024, 1024), Image.Resampling.LANCZOS)
        im_clean = Image.fromarray(dilate_uv_gutters(np.array(im), iters=6))
        im_clean.save(raw_p, optimize=True)

        px = im_clean.resize((512, 512), Image.Resampling.LANCZOS)
        px = ImageEnhance.Color(px).enhance(1.18)
        px = ImageEnhance.Contrast(px).enhance(1.08)
        px_q = px.quantize(colors=64, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE).convert("RGB")
        out_p = raw_p.replace("_raw_tex.png", "_pixel_tex.png")
        px_q.save(out_p, optimize=True)
        print(f"Quantized {os.path.basename(out_p)} ({os.path.getsize(out_p):,} bytes)")


if __name__ == "__main__":
    main()
