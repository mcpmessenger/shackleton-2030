#!/usr/bin/env python3
"""Compute the locked 2030 mission date ephemeris for Shackleton Site04 LZ.

Uses analytical Meeus Ch. 25 (Sun), Ch. 47 (Moon), and Ch. 53 (optical libration)
checked directly against the baked Site04 LOLA DEM horizon profile
(game/data/shackleton_dem.bin).
"""

import math
import pathlib
import struct
from datetime import datetime, timedelta, timezone
import numpy as np

ROOT = pathlib.Path(r"C:\Users\senti\shackleton-2028")
DEM_BIN = ROOT / "game" / "data" / "shackleton_dem.bin"

MOON_RADIUS_M = 1_737_400.0
STEREO_X0 = -9000.0
STEREO_Y0 = 1000.0  # top row (row=0) is y=+1000 m, bottom row (row=n-1) is y=-15000 m

# Shackleton Site04 rim-ridge landing zone (high, flat, crater floor just to the East)
LZ_R = 40
LZ_C = 38


def julian_date(dt: datetime) -> float:
    y, m = dt.year, dt.month
    d = dt.day + (dt.hour + dt.minute / 60.0 + dt.second / 3600.0) / 24.0
    if m <= 2:
        y -= 1
        m += 12
    a = y // 100
    b = 2 - a + a // 4
    return int(365.25 * (y + 4716)) + int(30.6001 * (m + 1)) + d + b - 1524.5


def norm360(x: float) -> float:
    return x % 360.0


def dem_horizon_el(dem: np.ndarray, cell_m: float, r0: int, c0: int, lon_e_deg: float, eye_h: float = 25.0) -> float:
    """Max terrain elevation angle (deg) from (r0, c0, +eye_h) toward selenographic longitude lon_e_deg."""
    n = dem.shape[0]
    rad_lon = math.radians(lon_e_deg)
    # South Polar Stereographic (lon_0=0E, lat_0=-90): +Y -> 0E, +X -> 90E
    dcol = math.sin(rad_lon)
    drow = -math.cos(rad_lon)
    z0 = float(dem[r0, c0]) + eye_h
    max_el = -90.0
    for step in range(1, n):
        cc = c0 + dcol * step
        rr = r0 + drow * step
        if cc < 0.0 or cc > n - 1 or rr < 0.0 or rr > n - 1:
            break
        ci = int(math.floor(cc))
        ri = int(math.floor(rr))
        fc = cc - ci
        fr = rr - ri
        ci1 = min(n - 1, ci + 1)
        ri1 = min(n - 1, ri + 1)
        z = (
            dem[ri, ci] * (1.0 - fc) * (1.0 - fr)
            + dem[ri, ci1] * fc * (1.0 - fr)
            + dem[ri1, ci] * (1.0 - fc) * fr
            + dem[ri1, ci1] * fc * fr
        )
        el = math.degrees(math.atan2(float(z) - z0, step * cell_m))
        if el > max_el:
            max_el = el
    return max_el


def moon_earth_sun(dt: datetime, lat_deg: float, lon_e_deg: float):
    jd = julian_date(dt)
    T = (jd - 2451545.0) / 36525.0

    Lp = norm360(218.3164477 + 481267.88123421 * T - 0.0015786 * T * T)
    D = norm360(297.8501921 + 445267.1114034 * T - 0.0018819 * T * T)
    M = norm360(357.5291092 + 35999.0502909 * T - 0.0001536 * T * T)
    Mp = norm360(134.9633964 + 477198.8675055 * T + 0.0087414 * T * T)
    F = norm360(93.2720950 + 483202.0175233 * T - 0.0036539 * T * T)
    Om = norm360(125.0445479 - 1934.1362891 * T + 0.0020754 * T * T)
    E = 1.0 - 0.002516 * T - 0.0000074 * T * T

    r = math.radians
    sum_l = (
        6288774 * math.sin(r(Mp))
        + 1274027 * math.sin(r(2 * D - Mp))
        + 658314 * math.sin(r(2 * D))
        + 213618 * math.sin(r(2 * Mp))
        - 185116 * E * math.sin(r(M))
        - 114332 * math.sin(r(2 * F))
        + 58793 * math.sin(r(2 * D - 2 * Mp))
        + 57066 * E * math.sin(r(2 * D - M - Mp))
        + 53322 * math.sin(r(2 * D + Mp))
        + 45758 * E * math.sin(r(2 * D - M))
        - 40923 * E * math.sin(r(M - Mp))
        - 34720 * math.sin(r(D))
        - 30383 * E * math.sin(r(M + Mp))
        + 15327 * math.sin(r(2 * D - 2 * F))
    )
    sum_b = (
        5128122 * math.sin(r(F))
        + 280602 * math.sin(r(Mp + F))
        + 277693 * math.sin(r(Mp - F))
        + 173237 * math.sin(r(2 * D - F))
        + 55413 * math.sin(r(2 * D - Mp + F))
        + 46271 * math.sin(r(2 * D - Mp - F))
        + 32573 * math.sin(r(2 * D + F))
    )
    lam_m = Lp + sum_l / 1e6
    bet_m = sum_b / 1e6

    # IAU inclination of lunar mean equator to ecliptic (deg)
    I = 1.54242

    # Sub-Earth selenographic lat/lon (Meeus Ch. 53)
    # Direction Moon -> Earth is opposite Earth -> Moon: ecliptic (lam_m + 180, -bet_m)
    def sub_body(lam_deg: float, bet_deg: float):
        W = r(lam_deg - Om)
        b_rad = r(bet_deg)
        sin_phi = -math.sin(W) * math.cos(b_rad) * math.sin(r(I)) - math.sin(b_rad) * math.cos(r(I))
        phi = math.degrees(math.asin(max(-1.0, min(1.0, sin_phi))))
        a_num = math.sin(W) * math.cos(b_rad) * math.cos(r(I)) - math.sin(b_rad) * math.sin(r(I))
        a_den = math.cos(W) * math.cos(b_rad)
        a_deg = math.degrees(math.atan2(a_num, a_den))
        lon = ((a_deg - F + 180.0) % 360.0) - 180.0
        return phi, lon

    # NOTE: Meeus 53.1 uses lam_m (Earth->Moon) to yield sub-Earth point directly with the -180 shift
    # Verify: at D=0 (New Moon), lam_m=lam_s; sub-Earth is ~0 deg lon, sub-Sun is ~180 deg lon.
    lat_e, lon_e = sub_body(lam_m, bet_m)

    # Geocentric Sun ecliptic longitude (Meeus Ch. 25)
    L0 = norm360(280.46646 + 36000.76983 * T)
    C_s = (
        (1.914602 - 0.004817 * T) * math.sin(r(M))
        + 0.019993 * math.sin(r(2 * M))
        + 0.000289 * math.sin(r(3 * M))
    )
    lam_s = L0 + C_s
    # Moon -> Sun vector matches Earth -> Sun vector (opposite to Earth -> Moon at Full Moon D=180)
    # Since sub_body(lam_m) maps the Earth->Moon vector to sub-Earth, map lam_s+180 to sub-Sun.
    lat_s, lon_s = sub_body(lam_s + 180.0, 0.0)

    def to_az_el(lat_b: float, lon_b: float):
        phi = r(lat_deg)
        phi_b = r(lat_b)
        dlon = r(lon_b - lon_e_deg)
        sin_el = math.sin(phi) * math.sin(phi_b) + math.cos(phi) * math.cos(phi_b) * math.cos(dlon)
        el = math.degrees(math.asin(max(-1.0, min(1.0, sin_el))))
        y_n = math.cos(phi) * math.sin(phi_b) - math.sin(phi) * math.cos(phi_b) * math.cos(dlon)
        x_e = math.cos(phi_b) * math.sin(dlon)
        az = norm360(math.degrees(math.atan2(x_e, y_n)))
        return az, el, norm360(lon_b)

    s_az, s_el, s_lon = to_az_el(lat_s, lon_s)
    e_az, e_el, e_lon = to_az_el(lat_e, lon_e)

    # Sanity check: Earth illumination fraction from Moon = 100% at New Moon (D=0), 0% at Full Moon (D=180)
    # Vector Moon->Earth vs Moon->Sun angle:
    phase_ang = abs(((D + 180.0) % 360.0) - 180.0)
    earth_illum = 0.5 * (1.0 + math.cos(r(phase_ang)))
    # Also compute Sun-Earth angular separation as seen from Moon to cross-check:
    dot_se = (
        math.sin(r(lat_s)) * math.sin(r(lat_e))
        + math.cos(r(lat_s)) * math.cos(r(lat_e)) * math.cos(r(lon_s - lon_e))
    )
    sep_deg = math.degrees(math.acos(max(-1.0, min(1.0, dot_se))))
    earth_illum_vec = 0.5 * (1.0 - math.cos(r(sep_deg)))
    return {
        "sun_az": s_az, "sun_el": s_el, "sun_lon": s_lon, "sub_sun_lat": lat_s, "sub_sun_lon": lon_s,
        "earth_az": e_az, "earth_el": e_el, "earth_lon": e_lon, "sub_earth_lat": lat_e, "sub_earth_lon": lon_e,
        "earth_illum": earth_illum_vec,
        "earth_illum_D": earth_illum,
        "sun_earth_sep": sep_deg,
        "D": D,
    }


def main():
    with open(DEM_BIN, "rb") as f:
        magic = f.read(4)
        n, tile_m, min_e, max_e = struct.unpack("<Ifff", f.read(16))
        dem = np.frombuffer(f.read(), dtype="<f4").reshape((n, n))
    assert magic == b"SHK1"
    cell_m = tile_m / (n - 1)
    gy, gx = np.gradient(dem, cell_m)
    slope = math.degrees(math.atan(math.hypot(gx[LZ_R, LZ_C], gy[LZ_R, LZ_C])))
    sx = STEREO_X0 + LZ_C * cell_m
    sy = STEREO_Y0 - LZ_R * cell_m
    lon_e = math.degrees(math.atan2(sx, sy))
    lat_s = -90.0 + math.degrees(2.0 * math.atan(math.hypot(sx, sy) / (2.0 * MOON_RADIUS_M)))
    elev = float(dem[LZ_R, LZ_C])

    print(f"Site04 LZ: grid=({LZ_R},{LZ_C}) stereo=({sx:.1f},{sy:.1f})m lat={lat_s:.4f}S lon={lon_e:.2f}E elev={elev:.1f}m slope={slope:.2f}deg")

    t0 = datetime(2030, 1, 1, 12, 0, tzinfo=timezone.utc)
    # Search 2030 for best polar landing date:
    # - Sun strictly in polar band (0.3..1.45 deg, grazing lit rim)
    # - Earth clearly above local DEM horizon (+5 deg margin)
    # - Earth nicely lit gibbous (50..85% so real VIIRS clouds + crisp terminator show!)
    # - Good azimuth separation (Sun side-lighting the Shackleton rim relative to Earth)
    cands = []
    for day in range(365):
        dt = t0 + timedelta(days=day)
        ep = moon_earth_sun(dt, lat_s, lon_e)
        h_e = dem_horizon_el(dem, cell_m, LZ_R, LZ_C, ep["earth_lon"], eye_h=25.0)
        h_s = dem_horizon_el(dem, cell_m, LZ_R, LZ_C, ep["sun_lon"], eye_h=25.0)
        if 0.3 <= ep["sun_el"] <= 1.45 and (ep["earth_el"] - h_e) > 5.0 and 0.45 <= ep["earth_illum"] <= 0.88 and (ep["sun_el"] - h_s) > 0.5:
            # Prefer high Earth clearance + ~70% gibbous illumination
            score = (ep["earth_el"] - h_e) - abs(ep["earth_illum"] - 0.72) * 8.0
            cands.append((score, ep["earth_el"] - h_e, dt, ep, h_e, h_s))

    print(f"Found {len(cands)} candidate dates in 2030 (Sun 0.3..1.45 deg lit, Earth > h+5 deg, gibbous 45..88%)")
    cands.sort(key=lambda x: x[0], reverse=True)
    for score, margin, dt, ep, h_e, h_s in cands[:8]:
        ds = dt.strftime("%Y-%m-%dT%H:%MZ")
        print(
            f"  {ds}  sun_el={ep['sun_el']:+.2f} (h={h_s:+.2f}) sun_az={ep['sun_az']:5.1f}  "
            f"earth_el={ep['earth_el']:+.2f} (h={h_e:+.2f}, clr={margin:+.2f}) earth_az={ep['earth_az']:5.1f}  "
            f"e_lat={ep['sub_earth_lat']:+.2f} e_lon={ep['sub_earth_lon']:+.2f} sep={ep['sun_earth_sep']:.0f}deg illum={ep['earth_illum']*100:.0f}%(D:{ep['earth_illum_D']*100:.0f}%)"
        )

    if cands:
        score, margin, dt, ep, h_e, h_s = cands[0]
        print("\nLOCKED:")
        print(
            f"[DATELOCK] date={dt.strftime('%Y-%m-%dT%H:%MZ')} "
            f"sun_az={ep['sun_az']:.1f} sun_el={ep['sun_el']:.2f} "
            f"earth_az={ep['earth_az']:.1f} earth_el={ep['earth_el']:.2f} "
            f"earth_visible=true"
        )
        print(
            f"  Extra: lz_lat={lat_s:.4f} lz_lon={lon_e:.2f} lz_elev={elev:.1f}m lz_slope={slope:.2f}deg "
            f"earth_horizon={h_e:.2f}deg earth_clearance={margin:.2f}deg sun_horizon={h_s:.2f}deg "
            f"sub_sun=({ep['sub_sun_lat']:.2f},{ep['sub_sun_lon']:.2f}) "
            f"sub_earth=({ep['sub_earth_lat']:.2f},{ep['sub_earth_lon']:.2f}) "
            f"earth_illum={ep['earth_illum']*100:.0f}% earth_orientation=south_pole_up(upside_down)"
        )


if __name__ == "__main__":
    main()
