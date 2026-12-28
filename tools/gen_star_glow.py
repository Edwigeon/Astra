#!/usr/bin/env python3
"""Offline generator for Astra's shared 256x256 radial star glow .simg mask.

Follows SC-32 .simg v1 format:
  16-byte LE header: magic="SIMG", version=1, target_plane=2, width, height, flags=1 (MASKED)
  payload: indices[w*h] (S144 palette indices) + 1-bit LSB-first mask[(w*h+7)//8]

Usage:
  python3 tools/gen_star_glow.py [--size 256] [--core 0.22] [--power 2.6] [--out assets/textures/star_glow.simg]
"""
import argparse
import math
import os
import struct

# SC-32 canonical 4x4 Bayer matrix (SC32_MANUAL.md section 2.4)
BAYER_4X4 = [
    [ 0,  8,  2, 10],
    [12,  4, 14,  6],
    [ 3, 11,  1,  9],
    [15,  7, 13,  5],
]

# Recursively expand 4x4 -> 8x8 Bayer matrix (64 levels) to avoid concentric banding
def make_bayer_8x8():
    m = [[0] * 8 for _ in range(8)]
    for y in range(4):
        for x in range(4):
            v = BAYER_4X4[y][x] * 4
            m[y][x]         = v + 0
            m[y + 4][x + 4] = v + 1
            m[y][x + 4]     = v + 2
            m[y + 4][x]     = v + 3
    return m

BAYER_8X8 = make_bayer_8x8()

TINT_PALETTES = {
    # (core, inner, mid, outer) S144 palette indices
    "neutral": (143, 47, 45, 44),
    "gold":    (143, 47, 23, 22),
    "cyan":    (143, 47, 31, 30),
    "crimson": (143, 47, 19, 18),
}


def coverage(r: float, r_core: float, power: float) -> float:
    if r <= r_core:
        return 1.0
    if r >= 1.0:
        return 0.0
    t = (r - r_core) / (1.0 - r_core)
    return (1.0 - t) ** power


def generate(size: int, r_core: float, power: float, tint: str, out_path: str):
    c_core, c_in, c_mid, c_out = TINT_PALETTES[tint]
    half = (size - 1) * 0.5
    inv_half = 1.0 / max(1.0, half)
    indices = bytearray(size * size)
    mask = bytearray((size * size + 7) // 8)
    opaque_count = 0

    for y in range(size):
        dy = (y - half) * inv_half
        dy2 = dy * dy
        by = BAYER_8X8[y & 7]
        row_off = y * size
        for x in range(size):
            dx = (x - half) * inv_half
            r = math.sqrt(dx * dx + dy2)
            cov = coverage(r, r_core, power)
            thresh = (by[x & 7] + 0.5) / 64.0
            pi = row_off + x
            if cov > thresh:
                mask[pi >> 3] |= (1 << (pi & 7))
                opaque_count += 1
                if r <= 0.34:
                    indices[pi] = c_core
                elif r <= 0.58:
                    indices[pi] = c_in
                elif r <= 0.80:
                    indices[pi] = c_mid
                else:
                    indices[pi] = c_out
            else:
                indices[pi] = 88  # COL_VOID

    # Header: magic(4s), version(u8), target_plane(u8), width(u16), height(u16), flags(u8), reserved(5s)
    header = struct.pack("<4sBBHHB5s", b"SIMG", 1, 2, size, size, 1, b"\x00" * 5)
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(header)
        f.write(indices)
        f.write(mask)

    total = size * size
    print(f"Wrote {out_path}: {size}x{size}, flags=1 (MASKED), {len(header)+len(indices)+len(mask)} bytes")
    print(f"Opaque pixels: {opaque_count}/{total} ({100.0*opaque_count/total:.1f}%), raw 1-bit mask: {len(mask)} bytes")

    # Compact ASCII radial density check
    chars = " .:-=+*#%@"
    step = max(1, size // 32)
    for y in range(0, size, step * 2):
        line = []
        for x in range(0, size, step):
            hit = 0
            cnt = 0
            for sy in range(y, min(size, y + step * 2)):
                for sx in range(x, min(size, x + step)):
                    pi = sy * size + sx
                    cnt += 1
                    if (mask[pi >> 3] >> (pi & 7)) & 1:
                        hit += 1
            lvl = int((hit / max(1, cnt)) * (len(chars) - 1) + 0.5)
            line.append(chars[lvl])
        print("".join(line))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--size", type=int, default=256)
    ap.add_argument("--core", type=float, default=0.22)
    ap.add_argument("--power", type=float, default=2.6)
    ap.add_argument("--tint", choices=sorted(TINT_PALETTES.keys()), default="neutral")
    ap.add_argument("--out", default="assets/textures/star_glow.simg")
    args = ap.parse_args()
    generate(args.size, args.core, args.power, args.tint, args.out)


if __name__ == "__main__":
    main()
