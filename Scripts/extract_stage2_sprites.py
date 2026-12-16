#!/usr/bin/env python3
"""
High-Precision Stage 1-2 (FROSTBOUND REFINERY) 2.5D Concept Master Sheet Slicer & Alpha Matter (Build #8).

Reads the two confirmed Stage 1-2 2.5D realistic military concept master sheets (2x3 grids):
  - Sheet 1: Frostbound refinery tiles & industrial fortifications
      (0,0) tile_snow_rail_cross        (45° frosted concrete & freight rail crossing tile)
      (0,1) tile_snow_ground            (seamless square snowfield + tank tread ruts)
      (0,2) prop_snow_container         (snow military container cover + derived _destroyed rubble)
      (1,0) prop_fuel_pipeline          (frosted industrial fuel pipeline & storage tank)
      (1,1) prop_dragon_teeth           (concrete anti-tank dragon's teeth + barbed wire)
      (1,2) prop_snow_hq                (snow camo frontline HQ bunker + derived _destroyed ruin)
  - Sheet 2: 5 polar enemy vehicles + Frost Colossus Boss (each with 16-dir upright poses _00.._15)
      (0,0) enemy_snow_buggy            (faces SE on sheet -> mirrored to SW master for consistent 16-dir)
      (0,1) enemy_flame_tank            (faces SW on sheet)
      (0,2) enemy_jammer_truck          (faces SW on sheet)
      (1,0) enemy_rocket_carrier        (faces SE on sheet -> mirrored to SW master for consistent 16-dir)
      (1,1) enemy_flak_halftrack        (faces SW on sheet)
      (1,2) boss_frost_colossus         (faces SW on sheet)

Exports @1x / @2x / @3x transparent RGBA PNGs into GameAssets/Stage2/.
"""

import argparse
import math
import os
import random
from collections import deque
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageOps

DEFAULT_SHEET_1 = "/home/antigravity/upload/dbb55709-95a5-4743-8a7e-815e7b7a8e06/Gemini_Generated_Image_b404c21007b666e3.jpeg"
DEFAULT_SHEET_2 = "/home/antigravity/upload/dbb55709-95a5-4743-8a7e-815e7b7a8e06/Gemini_Generated_Image_8172bfadbbf6c98d.jpeg"


def clamp(v: float, lo: float = 0.0, hi: float = 255.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def sample_border_bg(im_rgb: Image.Image):
    w, h = im_rgb.size
    px = im_rgb.load()
    rs, gs, bs = [], [], []
    for x in range(0, w, 2):
        for y in (1, 2, h - 2, h - 3):
            if 0 <= y < h:
                r, g, b = px[x, y]
                rs.append(r); gs.append(g); bs.append(b)
    for y in range(0, h, 2):
        for x in (1, 2, w - 2, w - 3):
            if 0 <= x < w:
                r, g, b = px[x, y]
                rs.append(r); gs.append(g); bs.append(b)
    rs.sort(); gs.sort(); bs.sort()
    mid = len(rs) // 2
    return (float(rs[mid]), float(gs[mid]), float(bs[mid]))


def matte_sprite(
    crop_rgb: Image.Image,
    clear_holes: bool = False,
    bg_tol: float = 15.0,
    hole_tol: float = 11.5,
    preserve_shadow: bool = True,
) -> Image.Image:
    """
    Perimeter Flood-Fill + Enclosed Cutout Removal + Soft Alpha Matting + RGB Color Decontamination.
    Removes #1E242B slate-navy exterior and enclosed interior cutouts while preserving soft AO shadows.
    """
    w, h = crop_rgb.size
    px = crop_rgb.load()
    bg_r, bg_g, bg_b = sample_border_bg(crop_rgb)
    bg_luma = 0.299 * bg_r + 0.587 * bg_g + 0.114 * bg_b

    def bg_dist(r, g, b):
        dr = r - bg_r
        dg = g - bg_g
        db = b - bg_b
        return math.sqrt(dr * dr + dg * dg + db * db)

    # 1. Exterior Flood-Fill
    is_bg = [[False] * w for _ in range(h)]
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            r, g, b = px[x, y]
            if bg_dist(r, g, b) < bg_tol + 8.0 and not is_bg[y][x]:
                is_bg[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b = px[x, y]
            if bg_dist(r, g, b) < bg_tol + 8.0 and not is_bg[y][x]:
                is_bg[y][x] = True
                q.append((x, y))

    while q:
        cx, cy = q.popleft()
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and not is_bg[ny][nx]:
                r, g, b = px[nx, ny]
                d = bg_dist(r, g, b)
                luma = 0.299 * r + 0.587 * g + 0.114 * b
                if preserve_shadow and luma < bg_luma - 5.0 and cy > h * 0.45:
                    continue
                if d < bg_tol:
                    is_bg[ny][nx] = True
                    q.append((nx, ny))

    # 2. Enclosed interior cutout removal (barbed wire loops, radar truss, pipeline gaps, truck frame)
    if clear_holes:
        vis_hole = [[False] * w for _ in range(h)]
        for y in range(2, h - 2):
            for x in range(2, w - 2):
                if is_bg[y][x] or vis_hole[y][x]:
                    continue
                r, g, b = px[x, y]
                d = bg_dist(r, g, b)
                luma = 0.299 * r + 0.587 * g + 0.114 * b
                if d < hole_tol and (b - r) >= 5 and 20.0 <= luma <= 50.0:
                    pocket = []
                    pq = deque([(x, y)])
                    vis_hole[y][x] = True
                    while pq:
                        pxx, pyy = pq.popleft()
                        pocket.append((pxx, pyy))
                        for nx, ny in ((pxx - 1, pyy), (pxx + 1, pyy), (pxx, pyy - 1), (pxx, pyy + 1)):
                            if 1 <= nx < w - 1 and 1 <= ny < h - 1 and not is_bg[ny][nx] and not vis_hole[ny][nx]:
                                nr, ng, nb = px[nx, ny]
                                nd = bg_dist(nr, ng, nb)
                                nluma = 0.299 * nr + 0.587 * ng + 0.114 * nb
                                if nd < hole_tol + 3.5 and (nb - nr) >= 4 and 18.0 <= nluma <= 54.0:
                                    vis_hole[ny][nx] = True
                                    pq.append((nx, ny))
                    if len(pocket) >= 4:
                        for pxx, pyy in pocket:
                            is_bg[pyy][pxx] = True

    # 3. Distance-to-background map (up to 16 px)
    border_dist = [[99] * w for _ in range(h)]
    dq = deque()
    for y in range(h):
        for x in range(w):
            if is_bg[y][x]:
                border_dist[y][x] = 0
                dq.append((x, y))
    while dq:
        cx, cy = dq.popleft()
        cd = border_dist[cy][cx]
        if cd >= 16:
            continue
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and border_dist[ny][nx] > cd + 1:
                border_dist[ny][nx] = cd + 1
                dq.append((nx, ny))

    # 4. Build RGBA with soft AA & AO shadow preservation
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()

    for y in range(h):
        for x in range(w):
            if is_bg[y][x]:
                opx[x, y] = (0, 0, 0, 0)
                continue

            r, g, b = px[x, y]
            d = bg_dist(r, g, b)
            luma = 0.299 * r + 0.587 * g + 0.114 * b
            bd = border_dist[y][x]

            is_neutral_dark = (luma < bg_luma - 2.5) and (max(r, g, b) - min(r, g, b) <= 20)
            if preserve_shadow and is_neutral_dark and d < 35.0 and bd <= 15 and y > h * 0.45:
                sh_a = clamp((bg_luma - luma) / max(1.0, bg_luma) * 1.55, 0.08, 0.66)
                if bd <= 2:
                    sh_a *= (0.45 + 0.25 * bd)
                opx[x, y] = (8, 10, 14, int(sh_a * 255))
                continue

            if bd <= 2 and d < 40.0:
                alpha_f = clamp((d - (bg_tol * 0.65)) / 24.0, 0.0, 1.0)
                if alpha_f < 0.04:
                    opx[x, y] = (0, 0, 0, 0)
                else:
                    inv = 1.0 / max(alpha_f, 0.30)
                    dr = clamp(bg_r + (r - bg_r) * inv, 0, 255)
                    dg = clamp(bg_g + (g - bg_g) * inv, 0, 255)
                    db = clamp(bg_b + (b - bg_b) * inv, 0, 255)
                    opx[x, y] = (int(dr), int(dg), int(db), int(alpha_f * 255))
            else:
                opx[x, y] = (r, g, b, 255)

    return out


def keep_largest_component(rgba: Image.Image, alpha_thresh: int = 16) -> Image.Image:
    """Removes stray detached neighbor fragments (e.g. 4px bleed across cell boundary)."""
    w, h = rgba.size
    px = rgba.load()
    vis = [[False] * w for _ in range(h)]
    comps = []
    for y in range(h):
        for x in range(w):
            if px[x, y][3] >= alpha_thresh and not vis[y][x]:
                comp = []
                q = deque([(x, y)])
                vis[y][x] = True
                while q:
                    cx, cy = q.popleft()
                    comp.append((cx, cy))
                    for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                        if 0 <= nx < w and 0 <= ny < h and not vis[ny][nx] and px[nx, ny][3] >= alpha_thresh:
                            vis[ny][nx] = True
                            q.append((nx, ny))
                comps.append(comp)
    if not comps:
        return rgba
    best = max(comps, key=len)
    # Keep components >= 1.5% of largest (preserves thin antenna tips/wire, removes tiny stray corner specks)
    min_keep = max(40, int(len(best) * 0.015))
    keep = [[False] * w for _ in range(h)]
    for comp in comps:
        if len(comp) >= min_keep:
            for cx, cy in comp:
                keep[cy][cx] = True
    out = rgba.copy()
    opx = out.load()
    for y in range(h):
        for x in range(w):
            if not keep[y][x]:
                opx[x, y] = (0, 0, 0, 0)
    return out


def strip_diorama_earth_rim(rgba: Image.Image, trim_px: int = 34, feather_px: int = 14) -> Image.Image:
    """
    For Stage 1-2 snow props sitting on thick isometric diorama slabs, cleanly removes the
    entire vertical brown/dark earth cliff along the bottom V-edge and softly feathers the
    outer snow perimeter so fortifications sit natively in the snowfield.
    """
    im = keep_largest_component(rgba)
    w, h = im.size
    px = im.load()

    col_bottom = [-1] * w
    for x in range(w):
        for y in range(h - 1, -1, -1):
            if px[x, y][3] > 32:
                col_bottom[x] = y
                break

    for x in range(w):
        yb = col_bottom[x]
        if yb < 0:
            continue
        for dy in range(trim_px + feather_px):
            y = yb - dy
            if y < 0:
                break
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            is_snow = (r > 152 and g > 156 and b > 162) and (max(r, g, b) - min(r, g, b) < 42)
            # Strip the entire bottom vertical earth/concrete slab rim (including its bottom ink edge!)
            if dy < trim_px and not is_snow:
                px[x, y] = (0, 0, 0, 0)
            elif dy < trim_px + feather_px and is_snow:
                t = clamp((dy - (trim_px * 0.48)) / max(1.0, feather_px + trim_px * 0.52), 0.0, 1.0)
                t = t * t * (3.0 - 2.0 * t)
                px[x, y] = (r, g, b, int(a * t))

    # Feather outer 11px of flat snow edges so there's zero hard diamond border
    alpha_ch = im.split()[3]
    apx = alpha_ch.load()
    dist = [[99] * w for _ in range(h)]
    q = deque()
    for y in range(h):
        for x in range(w):
            if apx[x, y] < 16:
                dist[y][x] = 0
                q.append((x, y))
    while q:
        cx, cy = q.popleft()
        cd = dist[cy][cx]
        if cd >= 14:
            continue
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and dist[ny][nx] > cd + 1:
                dist[ny][nx] = cd + 1
                q.append((nx, ny))

    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            d = dist[y][x]
            is_snow = (r > 148 and g > 154 and b > 160) and (max(r, g, b) - min(r, g, b) < 46)
            if is_snow and d <= 12:
                f = clamp((d - 1.0) / 11.0, 0.0, 1.0)
                f = f * f * (3.0 - 2.0 * f)
                px[x, y] = (r, g, b, int(a * f))

    return keep_largest_component(im)


def trim_alpha_bbox(im: Image.Image, alpha_thresh: int = 12, pad: int = 2) -> Image.Image:
    w, h = im.size
    a = im.split()[3]
    apx = a.load()
    minx, miny, maxx, maxy = w, h, 0, 0
    for y in range(h):
        for x in range(w):
            if apx[x, y] >= alpha_thresh:
                if x < minx: minx = x
                if x > maxx: maxx = x
                if y < miny: miny = y
                if y > maxy: maxy = y
    if maxx <= minx or maxy <= miny:
        return im
    return im.crop((
        max(0, minx - pad),
        max(0, miny - pad),
        min(w, maxx + 1 + pad),
        min(h, maxy + 1 + pad),
    ))


def fit_to_square_canvas(sprite: Image.Image, canvas_px: int, fill_ratio: float = 0.90, y_bias: float = 0.0) -> Image.Image:
    trimmed = trim_alpha_bbox(sprite, alpha_thresh=10, pad=2)
    tw, th = trimmed.size
    target = int(canvas_px * fill_ratio)
    scale = min(target / max(1, tw), target / max(1, th))
    nw = max(1, int(round(tw * scale)))
    nh = max(1, int(round(th * scale)))
    resized = trimmed.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
    ox = (canvas_px - nw) // 2
    oy = int((canvas_px - nh) // 2 + canvas_px * y_bias)
    canvas.alpha_composite(resized, (ox, oy))
    return canvas


def build_seamless_snow_ground(snow_slab_rgb: Image.Image, out_px: int = 512) -> Image.Image:
    """
    Unwraps the isometric snow-and-tread-rut top diamond from Sheet 1 Cell (0,1) into a
    100% seamless square tileable arctic snowfield texture using dual-offset raised-cosine
    blending (zero seam lines across any tile boundary).
    """
    matted = matte_sprite(snow_slab_rgb, clear_holes=False, bg_tol=15.0, preserve_shadow=False)
    trimmed = trim_alpha_bbox(matted, alpha_thresh=30, pad=0)
    tw, th = trimmed.size
    cx = tw * 0.50
    cy = th * 0.445
    rx = tw * 0.43
    ry = th * 0.38

    src = trimmed.convert("RGB")
    spx = src.load()
    sq = Image.new("RGB", (out_px, out_px))
    qpx = sq.load()
    for j in range(out_px):
        v = (j / float(out_px)) - 0.5
        for i in range(out_px):
            u = (i / float(out_px)) - 0.5
            sx = cx + (u + v) * rx * 0.88
            sy = cy + (v - u) * ry * 0.88
            ix = int(clamp(sx, 0, tw - 1))
            iy = int(clamp(sy, 0, th - 1))
            qpx[i, j] = spx[ix, iy]

    # Raised-cosine weighted 4-way toroidal overlap synthesis -> mathematically C1-continuous across ALL edges!
    half = out_px // 2
    out = Image.new("RGBA", (out_px, out_px), (200, 210, 220, 255))
    opx = out.load()

    # Precompute 1D raised-cosine weights w(t) = 0.5 * (1 - cos(2*pi*t)) peaking at center, 0 at edges
    w1d = [0.5 * (1.0 - math.cos(2.0 * math.pi * (k + 0.5) / out_px)) for k in range(out_px)]

    for y in range(out_px):
        wy0 = w1d[y]
        y1 = (y + half) % out_px
        wy1 = w1d[y1]
        for x in range(out_px):
            wx0 = w1d[x]
            x1 = (x + half) % out_px
            wx1 = w1d[x1]

            w00 = wx0 * wy0
            w10 = wx1 * wy0
            w01 = wx0 * wy1
            w11 = wx1 * wy1
            wt = max(1e-6, w00 + w10 + w01 + w11)

            c00 = qpx[x, y]
            c10 = qpx[x1, y]
            c01 = qpx[x, y1]
            c11 = qpx[x1, y1]

            r = (c00[0] * w00 + c10[0] * w10 + c01[0] * w01 + c11[0] * w11) / wt
            g = (c00[1] * w00 + c10[1] * w10 + c01[1] * w01 + c11[1] * w11) / wt
            b = (c00[2] * w00 + c10[2] * w10 + c01[2] * w01 + c11[2] * w11) / wt
            # Slight cool arctic lift so battlefield reads unmistakably frosty and high-contrast under tanks
            r = clamp(r * 1.03 + 6, 0, 255)
            g = clamp(g * 1.05 + 10, 0, 255)
            b = clamp(b * 1.08 + 15, 0, 255)
            opx[x, y] = (int(r), int(g), int(b), 255)

    return out


def build_snow_rail_cross_tile(slab_rgb: Image.Image, target_w: int = 1290, target_h: int = 744) -> Image.Image:
    """
    Extracts the 45° frosted concrete & freight rail crossing tile (Sheet 1 Cell 0,0),
    trims the vertical lower concrete slab drop-off, and softly feathers the outer 10%
    diamond lip so it fuses seamlessly onto snow & extending rail/road corridors.
    """
    matted = matte_sprite(slab_rgb, clear_holes=False, bg_tol=15.0, preserve_shadow=False)
    trimmed = trim_alpha_bbox(matted, alpha_thresh=24, pad=0)
    tw, th = trimmed.size

    top_h = int(th * 0.90)
    top_face = trimmed.crop((0, 0, tw, top_h))
    resized = top_face.resize((target_w, target_h), Image.Resampling.LANCZOS)
    px = resized.load()
    cx, cy = target_w * 0.5, target_h * 0.5
    rx, ry = target_w * 0.495, target_h * 0.495

    for y in range(target_h):
        ny = abs(y - cy) / ry
        for x in range(target_w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            nx = abs(x - cx) / rx
            manh = nx + ny
            if manh > 0.985:
                px[x, y] = (0, 0, 0, 0)
            elif manh > 0.87:
                f = clamp((0.985 - manh) / 0.115, 0.0, 1.0)
                f = f * f * (3.0 - 2.0 * f)
                px[x, y] = (r, g, b, int(a * f))
    return resized


def derive_destroyed_snow_container(container_3x: Image.Image) -> Image.Image:
    """Derives a collapsed, scorched, snow-dusted shipping container wreck via proper alpha compositing."""
    w, h = container_3x.size
    squashed_h = max(1, int(h * 0.52))
    squashed = container_3x.resize((w, squashed_h), Image.Resampling.LANCZOS)
    squashed = ImageEnhance.Brightness(squashed).enhance(0.54)
    squashed = ImageEnhance.Color(squashed).enhance(0.55)

    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    out.alpha_composite(squashed, (0, int(h * 0.38)))

    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    cx, cy = w // 2, int(h * 0.64)
    for rad, alpha in ((int(w * 0.27), 95), (int(w * 0.19), 135), (int(w * 0.11), 165)):
        draw.ellipse((cx - rad, cy - int(rad * 0.56), cx + rad, cy + int(rad * 0.56)), fill=(22, 20, 18, alpha))

    rng = random.Random(2026)
    for _ in range(22):
        ox = rng.randint(-int(w * 0.26), int(w * 0.26))
        oy = rng.randint(-int(h * 0.12), int(h * 0.14))
        rw = rng.randint(14, 34)
        rh = rng.randint(8, 20)
        col = rng.choice([
            (74, 78, 70, 245),
            (54, 48, 42, 245),
            (204, 214, 224, 235),
            (132, 82, 44, 235),
        ])
        draw.polygon([
            (cx + ox, cy + oy),
            (cx + ox + rw, cy + oy - rh // 2),
            (cx + ox + int(rw * 0.8), cy + oy + rh // 2),
            (cx + ox - rw // 4, cy + oy + rh // 3),
        ], fill=col, outline=(20, 20, 22, 230))
    out.alpha_composite(overlay)
    return out


def derive_destroyed_snow_hq(hq_3x: Image.Image) -> Image.Image:
    """Derives a scorched, shattered snow HQ bunker ruin via proper alpha compositing."""
    w, h = hq_3x.size
    base = hq_3x.copy()
    bpx = base.load()
    for y in range(int(h * 0.34)):
        for x in range(w):
            r, g, b, a = bpx[x, y]
            if a > 0:
                fade = clamp((y - h * 0.20) / (h * 0.14), 0.0, 1.0)
                bpx[x, y] = (r, g, b, int(a * fade * 0.25))

    base = ImageEnhance.Brightness(base).enhance(0.52)
    base = ImageEnhance.Color(base).enhance(0.48)

    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    cx, cy = w // 2, int(h * 0.56)
    for rad, col in (
        (int(w * 0.24), (18, 18, 20, 145)),
        (int(w * 0.16), (12, 12, 14, 195)),
        (int(w * 0.10), (192, 68, 14, 155)),
        (int(w * 0.05), (255, 166, 42, 210)),
    ):
        draw.ellipse((cx - rad, cy - int(rad * 0.58), cx + rad, cy + int(rad * 0.58)), fill=col)
    base.alpha_composite(overlay)
    return base


def generate_16dir_vehicle_poses(master_sw_3x: Image.Image) -> list[Image.Image]:
    """
    Synthesizes 16 upright directional poses (0=N, 4=E, 8=S, 12=W) from a canonical SW-facing master:
      - Right-facing hemisphere (indices 0..7: N..SSE): horizontally mirrored master (SE-facing, 100% upright)
      - Left-facing hemisphere  (indices 8..15: S..NNW): original SW-facing master (100% upright)
      - Subtle banking/pitch tilt & foreshortening so vehicles look dynamic and never flip upside-down.
    """
    canvas_px = master_sw_3x.width
    master_se_3x = ImageOps.mirror(master_sw_3x)

    pose_specs = [
        (True,  +14.0, 0.95, 0.96),  # 00: N
        (True,  +12.0, 0.97, 0.97),  # 01: NNE
        (True,  +10.0, 0.99, 0.98),  # 02: NE
        (True,   +7.0, 1.00, 0.99),  # 03: ENE
        (True,   +3.5, 1.01, 1.00),  # 04: E
        (True,   +1.0, 1.00, 1.00),  # 05: ESE
        (True,   -2.0, 1.00, 1.00),  # 06: SE
        (True,   -7.5, 0.97, 0.98),  # 07: SSE
        (False,  +7.5, 0.97, 0.98),  # 08: S
        (False,  +3.0, 0.99, 0.99),  # 09: SSW
        (False,   0.0, 1.00, 1.00),  # 10: SW
        (False,  -3.5, 1.01, 1.00),  # 11: WSW
        (False,  -6.5, 1.01, 0.99),  # 12: W
        (False, -10.0, 0.99, 0.98),  # 13: WNW
        (False, -12.5, 0.97, 0.97),  # 14: NW
        (False, -14.5, 0.95, 0.96),  # 15: NNW
    ]

    poses = []
    for use_se, tilt_deg, sx, sy in pose_specs:
        src = master_se_3x if use_se else master_sw_3x
        nw = max(1, int(round(canvas_px * sx)))
        nh = max(1, int(round(canvas_px * sy)))
        scaled = src.resize((nw, nh), Image.Resampling.LANCZOS)
        rotated = scaled.rotate(tilt_deg, resample=Image.Resampling.BICUBIC, expand=True)
        out = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
        ox = (canvas_px - rotated.width) // 2
        oy = (canvas_px - rotated.height) // 2
        out.alpha_composite(rotated, (ox, oy))
        poses.append(out)
    return poses


def save_retina_set(im_3x: Image.Image, out_dir: str, base_name: str, logical_size: tuple[int, int]):
    os.makedirs(out_dir, exist_ok=True)
    lw, lh = logical_size
    for suffix, mult in (("", 1), ("@2x", 2), ("@3x", 3)):
        tw, th = lw * mult, lh * mult
        resized = im_3x if im_3x.size == (tw, th) else im_3x.resize((tw, th), Image.Resampling.LANCZOS)
        resized.save(os.path.join(out_dir, f"{base_name}{suffix}.png"), "PNG", optimize=True)


def build_qa_sheet(items: list[tuple[str, Image.Image]], qa_path: str):
    cols = 4
    rows = math.ceil(len(items) / cols)
    cell = 280
    sheet = Image.new("RGBA", (cols * cell, rows * cell), (180, 192, 204, 255))
    draw = ImageDraw.Draw(sheet)

    for y in range(0, rows * cell, 16):
        for x in range(0, cols * cell, 16):
            c = (212, 222, 232, 255) if ((x // 16 + y // 16) % 2 == 0) else (178, 190, 202, 255)
            draw.rectangle((x, y, x + 15, y + 15), fill=c)

    for idx, (label, img) in enumerate(items):
        r, c = divmod(idx, cols)
        x0, y0 = c * cell, r * cell
        thumb = img.copy()
        thumb.thumbnail((cell - 28, cell - 44), Image.Resampling.LANCZOS)
        ox = x0 + (cell - thumb.width) // 2
        oy = y0 + 26 + (cell - 40 - thumb.height) // 2
        sheet.alpha_composite(thumb, (ox, oy))
        draw.rectangle((x0 + 4, y0 + 4, x0 + cell - 4, y0 + 22), fill=(26, 34, 42, 210))
        draw.text((x0 + 10, y0 + 7), label, fill=(242, 246, 252, 255))

    os.makedirs(os.path.dirname(qa_path), exist_ok=True)
    sheet.save(qa_path, "PNG")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sheet1", default=DEFAULT_SHEET_1)
    parser.add_argument("--sheet2", default=DEFAULT_SHEET_2)
    parser.add_argument("--assets-dir", default="GameAssets/Stage2")
    parser.add_argument("--qa-out", default="")
    args = parser.parse_args()

    sheet1 = Image.open(args.sheet1).convert("RGB")
    sheet2 = Image.open(args.sheet2).convert("RGB")
    out_dir = args.assets_dir
    os.makedirs(out_dir, exist_ok=True)

    qa_items: list[tuple[str, Image.Image]] = []

    w1, h1 = sheet1.size
    cw1, ch1 = w1 // 3, h1 // 2

    def crop1(box):
        return sheet1.crop(box)

    # 1. tile_snow_rail_cross (0,0)
    rail_cross_3x = build_snow_rail_cross_tile(crop1((0, 0, cw1, ch1)), target_w=430 * 3, target_h=248 * 3)
    save_retina_set(rail_cross_3x, out_dir, "tile_snow_rail_cross", (430, 248))
    qa_items.append(("tile_snow_rail_cross", rail_cross_3x))

    # 2. tile_snow_ground (0,1) — C1-continuous seamless square winter ground tile
    snow_ground_3x = build_seamless_snow_ground(crop1((cw1, 0, cw1 * 2, ch1)), out_px=256 * 3)
    save_retina_set(snow_ground_3x, out_dir, "tile_snow_ground", (256, 256))
    qa_items.append(("tile_snow_ground", snow_ground_3x))

    # 3. prop_snow_container (0,2) + prop_snow_container_destroyed
    cont_raw = matte_sprite(crop1((cw1 * 2, 0, w1, ch1 - 2)), clear_holes=True, bg_tol=15.0, hole_tol=11.0)
    cont_clean = strip_diorama_earth_rim(cont_raw, trim_px=34, feather_px=14)
    cont_3x = fit_to_square_canvas(cont_clean, 200 * 3, fill_ratio=0.92, y_bias=0.02)
    save_retina_set(cont_3x, out_dir, "prop_snow_container", (200, 200))
    qa_items.append(("prop_snow_container", cont_3x))

    cont_dest_3x = derive_destroyed_snow_container(cont_3x)
    save_retina_set(cont_dest_3x, out_dir, "prop_snow_container_destroyed", (184, 184))
    qa_items.append(("prop_snow_container_dest", cont_dest_3x))

    # 4. prop_fuel_pipeline (1,0)
    pipe_raw = matte_sprite(crop1((0, ch1, cw1, h1)), clear_holes=True, bg_tol=15.0, hole_tol=11.0)
    pipe_clean = strip_diorama_earth_rim(pipe_raw, trim_px=34, feather_px=14)
    pipe_3x = fit_to_square_canvas(pipe_clean, 210 * 3, fill_ratio=0.93, y_bias=0.02)
    save_retina_set(pipe_3x, out_dir, "prop_fuel_pipeline", (210, 210))
    qa_items.append(("prop_fuel_pipeline", pipe_3x))

    # 5. prop_dragon_teeth (1,1)
    teeth_raw = matte_sprite(crop1((cw1, ch1, cw1 * 2, h1)), clear_holes=True, bg_tol=15.0, hole_tol=11.5)
    teeth_clean = strip_diorama_earth_rim(teeth_raw, trim_px=34, feather_px=14)
    teeth_3x = fit_to_square_canvas(teeth_clean, 156 * 3, fill_ratio=0.92, y_bias=0.02)
    save_retina_set(teeth_3x, out_dir, "prop_dragon_teeth", (156, 156))
    qa_items.append(("prop_dragon_teeth", teeth_3x))

    # 6. prop_snow_hq (1,2) + prop_snow_hq_destroyed
    hq_raw = matte_sprite(crop1((cw1 * 2, ch1 - 2, w1, h1)), clear_holes=True, bg_tol=15.0, hole_tol=11.5)
    hq_clean = strip_diorama_earth_rim(hq_raw, trim_px=34, feather_px=14)
    hq_3x = fit_to_square_canvas(hq_clean, 224 * 3, fill_ratio=0.93, y_bias=0.02)
    save_retina_set(hq_3x, out_dir, "prop_snow_hq", (224, 224))
    qa_items.append(("prop_snow_hq", hq_3x))

    hq_dest_3x = derive_destroyed_snow_hq(hq_3x)
    save_retina_set(hq_dest_3x, out_dir, "prop_snow_hq_destroyed", (224, 224))
    qa_items.append(("prop_snow_hq_destroyed", hq_dest_3x))

    w2, h2 = sheet2.size
    cw2, ch2 = w2 // 3, h2 // 2

    unit_specs = [
        ("enemy_snow_buggy",     (0,       0,   cw2,      ch2), 132, True,  True),
        ("enemy_flame_tank",     (cw2,     0,   cw2 * 2,  ch2), 152, False, False),
        ("enemy_jammer_truck",   (cw2 * 2, 0,   w2,       ch2), 154, False, True),
        ("enemy_rocket_carrier", (0,       ch2, cw2,      h2),  156, True,  False),
        ("enemy_flak_halftrack", (cw2,     ch2, cw2 * 2 - 14, h2), 148, False, True),
        ("boss_frost_colossus",  (cw2 * 2 - 6, ch2, w2,   h2),  276, False, False),
    ]

    for name, box, lpx, faces_se, clear_holes in unit_specs:
        raw = matte_sprite(sheet2.crop(box), clear_holes=clear_holes, bg_tol=15.0, hole_tol=10.5, preserve_shadow=True)
        raw = keep_largest_component(raw)
        canonical_sw = ImageOps.mirror(raw) if faces_se else raw
        master_3x = fit_to_square_canvas(canonical_sw, lpx * 3, fill_ratio=0.92, y_bias=0.02)
        save_retina_set(master_3x, out_dir, name, (lpx, lpx))
        poses = generate_16dir_vehicle_poses(master_3x)
        for idx, pose in enumerate(poses):
            save_retina_set(pose, out_dir, f"{name}_{idx:02d}", (lpx, lpx))
        qa_items.append((name, master_3x))

    if args.qa_out:
        build_qa_sheet(qa_items, args.qa_out)
        print(f"QA contact sheet written to {args.qa_out}")

    total_pngs = len([f for f in os.listdir(out_dir) if f.endswith(".png")])
    print(f"Stage 1-2 sprite extraction complete: {total_pngs} PNGs saved in {out_dir}")


if __name__ == "__main__":
    main()
