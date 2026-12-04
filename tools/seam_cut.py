#!/usr/bin/env python3
"""Make a texture tile without blur: min-error seam cuts instead of a blend.

comfy_runner's pbr-texture step blends each edge band with a half-shifted copy
of the image, which leaves ghost blocks (soft bands) at the tile edges. This
takes the raw ComfyUI output instead, applies the same delighting, and wraps
it with image-quilting style cuts: roll the image by half so its old edges meet
in the middle, then stitch the original (continuous there) back in along the
two lowest-difference paths either side of the centre. Every pixel comes from
the image itself, unblended. Paths start and end on the same row/column, so
the other axis still wraps. Normal and roughness are re-derived the way
comfy_runner derives them.

  ~/asset-tools/venv/bin/python tools/seam_cut.py <raw.png> <out_albedo.png> [--band 0.12]
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image


def delight(arr: np.ndarray) -> np.ndarray:
    # Same low-frequency light flattening as comfy_runner.make_seamless_and_derive_pbr_maps.
    luma = 0.2126 * arr[:, :, 0] + 0.7152 * arr[:, :, 1] + 0.0722 * arr[:, :, 2]
    mean_luma = float(np.mean(luma))
    low = luma.copy()
    for shift in (8, 16, 32):
        low = 0.25 * (np.roll(low, shift, 0) + np.roll(low, -shift, 0) + np.roll(low, shift, 1) + np.roll(low, -shift, 1))
    corr = np.clip(mean_luma / np.maximum(low, 0.08), 0.75, 1.35)[:, :, None]
    return np.clip(arr * corr, 0.0, 1.0)


def min_path(cost: np.ndarray, start: int) -> tuple[float, np.ndarray]:
    """Cheapest top-to-bottom path through cost (rows x cols), one column per
    row, moving at most one column per row, starting and ending at `start`."""
    h, w = cost.shape
    big = 1e18
    acc = np.full((h, w), big)
    back = np.zeros((h, w), dtype=np.int64)
    acc[0, start] = cost[0, start]
    for y in range(1, h):
        prev = acc[y - 1]
        left = np.concatenate([[big], prev[:-1]])
        right = np.concatenate([prev[1:], [big]])
        stack = np.stack([left, prev, right])
        k = np.argmin(stack, axis=0)
        acc[y] = stack[k, np.arange(w)] + cost[y]
        back[y] = np.arange(w) + (k - 1)
    path = np.zeros(h, dtype=np.int64)
    path[-1] = start
    for y in range(h - 1, 0, -1):
        path[y - 1] = back[y, path[y]]
    return float(acc[-1, start]), path


def best_wrapping_path(cost: np.ndarray, step: int = 4) -> np.ndarray:
    best = None
    for s in range(1, cost.shape[1] - 1, step):
        c, p = min_path(cost, s)
        if best is None or c < best[0]:
            best = (c, p)
    return best[1]


def wrap_x(arr: np.ndarray, band: int) -> np.ndarray:
    """Make arr tile across x. Returns an image the same size."""
    h, w, _ = arr.shape
    c = w // 2
    rolled = np.roll(arr, c, axis=1)  # old left/right edges now meet at column c
    diff = ((rolled - arr) ** 2).sum(axis=2)
    lo = c - band
    hi = c + band
    p1 = best_wrapping_path(diff[:, lo:c]) + lo        # rolled -> original
    p2 = best_wrapping_path(diff[:, c:hi]) + c         # original -> rolled
    out = rolled.copy()
    cols = np.arange(w)[None, :]
    use_orig = (cols >= p1[:, None]) & (cols < p2[:, None])
    out[use_orig] = arr[use_orig]
    return out


def derive_maps(arr: np.ndarray, albedo_path: Path, normal_strength: float = 2.4) -> None:
    hm = 0.2126 * arr[:, :, 0] + 0.7152 * arr[:, :, 1] + 0.0722 * arr[:, :, 2]
    dx = (np.roll(hm, -1, 1) - np.roll(hm, 1, 1)) * normal_strength
    dy = (np.roll(hm, -1, 0) - np.roll(hm, 1, 0)) * normal_strength
    n = np.sqrt(dx * dx + dy * dy + 1.0)
    rgb = np.stack([-dx / n * 0.5 + 0.5, dy / n * 0.5 + 0.5, 1.0 / n * 0.5 + 0.5], axis=-1)
    Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8)).save(albedo_path.with_name(albedo_path.stem + "_normal.png"))
    h_min, h_max = float(np.percentile(hm, 5)), float(np.percentile(hm, 95))
    rough = 0.92 - 0.28 * np.clip((hm - h_min) / max(h_max - h_min, 1e-4), 0.0, 1.0)
    Image.fromarray(np.clip(np.repeat(rough[:, :, None], 3, -1) * 255.0, 0, 255).astype(np.uint8)).save(albedo_path.with_name(albedo_path.stem + "_roughness.png"))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("raw")
    ap.add_argument("out")
    ap.add_argument("--band", type=float, default=0.12, help="search band each side of centre, fraction of size")
    a = ap.parse_args()
    arr = np.asarray(Image.open(a.raw).convert("RGB"), dtype=np.float64) / 255.0
    arr = delight(arr)
    b = int(arr.shape[1] * a.band)
    arr = wrap_x(arr, b)
    arr = np.transpose(wrap_x(np.transpose(arr, (1, 0, 2)), b), (1, 0, 2))
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8)).save(out)
    derive_maps(arr, out)
    print("ok", out)


if __name__ == "__main__":
    main()
