#!/usr/bin/env python3
"""Bake NASA GSFC PGDA Site04 LOLA 5 m/px Shackleton DEM + GIBS VIIRS Earth texture
into compact runtime assets for Shackleton 2030 (Wave 1 polish).

Outputs:
  - game/data/shackleton_dem.bin           (97x97 float32 curved elevations in meters)
  - game/textures/shackleton_lola_normals.png (512x512 RGBA: nx, nz, shadow_vis, norm_elev)
  - game/textures/earth_viirs_recent.jpg   (2048x1024 Lanczos downsample of NASA GIBS VIIRS)
  - evidence/shackleton-dem-preview.png    (diagnostic top-down relief + baked shadow preview)
"""

import pathlib
import struct
import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None

ROOT = pathlib.Path(r"C:\Users\senti\shackleton-2028")
TIFF_PATH = ROOT / "assets" / "real-data" / "moon" / "Site04_final_adj_5mpp_surf.tif"
EARTH_SRC = ROOT / "assets" / "real-data" / "earth" / "gibs-viirs-truecolor-latest-wmts.jpg"

OUT_BIN = ROOT / "game" / "data" / "shackleton_dem.bin"
OUT_NORM = ROOT / "game" / "textures" / "shackleton_lola_normals.png"
OUT_EARTH = ROOT / "game" / "textures" / "earth_viirs_recent.jpg"
OUT_PREVIEW = ROOT / "evidence" / "shackleton-dem-preview.png"

MOON_RADIUS_M = 1_737_400.0
PIXEL_SCALE_M = 5.0
GRID_N = 97
NORM_N = 512

# Polar solar grazing vector in DEM space (dx, dy in grid px, dz in meters/px equiv).
# Points toward the Sun from the terrain surface (from upper-left-back across the rim).
SUN_ELEV_DEG = 3.2
SUN_AZIMUTH_DEG = 215.0  # shines from SW-ish across Shackleton's rim toward the crater bowl


def area_downsample(arr: np.ndarray, out_n: int) -> np.ndarray:
    """Fast box/bilinear resample onto out_n x out_n vertices using PIL float32."""
    im = Image.fromarray(arr.astype(np.float32), mode="F")
    im_ds = im.resize((out_n, out_n), resample=Image.Resampling.BILINEAR)
    return np.array(im_ds, dtype=np.float32)


def raymarch_polar_shadows(elev: np.ndarray, cell_m: float, elev_deg: float, az_deg: float) -> np.ndarray:
    """Vectorized horizon ray-march on the curved LOLA DEM for true polar cast shadows."""
    h, w = elev.shape
    az_rad = np.deg2rad(az_deg)
    el_rad = np.deg2rad(elev_deg)
    dir_x = np.cos(az_rad)
    dir_y = np.sin(az_rad)
    slope_tan = np.tan(el_rad)

    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    shadow = np.ones((h, w), dtype=np.float32)
    # March up to 240 cells (~7.5 km at 31.25 m/px) with exponential soft penumbra edge
    max_steps = 240
    # Compute step heights at several distances
    max_diff = np.full((h, w), -1e9, dtype=np.float32)
    step_list = list(range(1, 64, 1)) + list(range(64, max_steps, 3))
    for s in step_list:
        sx = np.clip(np.rint(xx + dir_x * s).astype(np.int32), 0, w - 1)
        sy = np.clip(np.rint(yy + dir_y * s).astype(np.int32), 0, h - 1)
        ray_h = elev + (s * cell_m) * slope_tan
        diff = elev[sy, sx] - ray_h
        max_diff = np.maximum(max_diff, diff)

    # Convert max occlusion height (m) into smooth penumbra factor [0..1]
    shadow = np.clip(1.0 - (max_diff + 15.0) / 85.0, 0.0, 1.0)
    # Ensure deep crater floor stays starkly dark
    return shadow


def main() -> None:
    OUT_BIN.parent.mkdir(parents=True, exist_ok=True)
    OUT_NORM.parent.mkdir(parents=True, exist_ok=True)
    OUT_PREVIEW.parent.mkdir(parents=True, exist_ok=True)

    print(f"Loading {TIFF_PATH} ...")
    im = Image.open(TIFF_PATH)
    dem_raw = np.array(im, dtype=np.float32)
    h, w = dem_raw.shape
    tile_size_m = float(w) * PIXEL_SCALE_M
    raw_min = float(np.nanmin(dem_raw))
    raw_max = float(np.nanmax(dem_raw))
    print(f"  Raw DEM: {w}x{h} ({tile_size_m:.0f}m x {tile_size_m:.0f}m), min={raw_min:.2f}m max={raw_max:.2f}m relief={raw_max - raw_min:.2f}m")

    # Apply exact lunar curvature drop d^2 / (2R) relative to tile center
    ys = (np.arange(h, dtype=np.float32) - (h - 1) * 0.5) * PIXEL_SCALE_M
    xs = (np.arange(w, dtype=np.float32) - (w - 1) * 0.5) * PIXEL_SCALE_M
    xx, yy = np.meshgrid(xs, ys)
    d2 = xx * xx + yy * yy
    curv_drop = d2 / (2.0 * MOON_RADIUS_M)
    dem_curved = dem_raw - curv_drop
    c_min = float(np.nanmin(dem_curved))
    c_max = float(np.nanmax(dem_curved))
    print(f"  Curvature drop: center=0.00m edge_mid={curv_drop[0, w // 2]:.2f}m corner={curv_drop[0, 0]:.2f}m")
    print(f"  Curved DEM: min={c_min:.2f}m max={c_max:.2f}m relief={c_max - c_min:.2f}m")

    # 1. Bake 97x97 heightmap binary (SHK1 header + float32 row-major)
    dem_grid = area_downsample(dem_curved, GRID_N)
    # Write binary header: magic(4), grid_n(u32), tile_size_m(f32), min_elev(f32), max_elev(f32)
    b_min = float(dem_grid.min())
    b_max = float(dem_grid.max())
    with open(OUT_BIN, "wb") as f:
        f.write(b"SHK1")
        f.write(struct.pack("<Ifff", GRID_N, tile_size_m, b_min, b_max))
        f.write(dem_grid.astype("<f4").tobytes())
    print(f"  Wrote {OUT_BIN} ({OUT_BIN.stat().st_size} bytes), {GRID_N}x{GRID_N} min={b_min:.2f}m max={b_max:.2f}m")

    # 2. Bake 512x512 RGBA normal + polar shadow + normalized elevation map
    dem_512 = area_downsample(dem_curved, NORM_N)
    cell_m = tile_size_m / float(NORM_N - 1)
    dz_dy, dz_dx = np.gradient(dem_512, cell_m)
    # Godot space: +X east (col), +Y up (elevation), +Z south (row)
    nx = -dz_dx
    ny = np.ones_like(nx)
    nz = -dz_dy
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nx *= inv_len
    nz *= inv_len

    print(f"  Ray-marching polar cast shadows (elev={SUN_ELEV_DEG}°, az={SUN_AZIMUTH_DEG}°) ...")
    shadow_vis = raymarch_polar_shadows(dem_512, cell_m, SUN_ELEV_DEG, SUN_AZIMUTH_DEG)
    norm_elev = np.clip((dem_512 - c_min) / (c_max - c_min + 1e-6), 0.0, 1.0)

    rgba = np.zeros((NORM_N, NORM_N, 4), dtype=np.uint8)
    rgba[..., 0] = np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    rgba[..., 1] = np.clip((nz * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    rgba[..., 2] = np.clip(shadow_vis * 255.0, 0, 255).astype(np.uint8)
    rgba[..., 3] = np.clip(norm_elev * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(rgba, mode="RGBA").save(OUT_NORM)
    print(f"  Wrote {OUT_NORM} ({OUT_NORM.stat().st_size} bytes)")

    # Diagnostic shaded preview for visual inspection
    sun_az = np.deg2rad(SUN_AZIMUTH_DEG)
    sun_el = np.deg2rad(SUN_ELEV_DEG)
    sx, sy, sz = np.cos(sun_az) * np.cos(sun_el), np.sin(sun_el), np.sin(sun_az) * np.cos(sun_el)
    ny_r = np.sqrt(np.clip(1.0 - nx * nx - nz * nz, 0.0, 1.0))
    ndl = np.clip(nx * sx + ny_r * sy + nz * sz, 0.0, 1.0)
    lit = np.clip((0.18 + 0.82 * norm_elev) * (ndl * 1.45 * shadow_vis + 0.03), 0.0, 1.0)
    prev = np.clip(lit * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(prev, mode="L").save(OUT_PREVIEW)
    print(f"  Wrote diagnostic preview {OUT_PREVIEW}")

    # 3. Downsample NASA GIBS VIIRS Earth JPG to 2048x1024 (zero pixel fabrication)
    earth_im = Image.open(EARTH_SRC).convert("RGB")
    earth_ds = earth_im.resize((2048, 1024), resample=Image.Resampling.LANCZOS)
    earth_ds.save(OUT_EARTH, format="JPEG", quality=92, optimize=True)
    print(f"  Wrote {OUT_EARTH} ({OUT_EARTH.stat().st_size} bytes), size={earth_ds.size}")


if __name__ == "__main__":
    main()
