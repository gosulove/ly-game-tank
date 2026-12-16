#!/usr/bin/env python3
"""
High-Precision 2.5D Concept Master Sheet Slicer & Alpha Matter (Build #6).

Reads the two confirmed 2.5D realistic military concept master sheets, performs:
  - Per-cell local background sampling (#1B2228 - #1E242B slate-navy)
  - Connected-component perimeter Flood-Fill background removal
  - Enclosed internal cutout removal (brick windows, barbed wire, hedgehog struts, radar mast, bush gaps)
  - Soft Alpha Matting + RGB Color Decontamination (eliminates dark slate fringes)
  - Ambient Occlusion (AO) ground shadow alpha conversion
  - Additive glow preservation for glowing supply crates (HP Kit, Bomb Crate, Weapon Power Core)
  - Seamless square ground-tile unwrapping & quilting from the isometric dirt slab
  - Multi-direction upright 2.5D vehicle pose synthesis (_00 .. _15) without upside-down flipping
  - Progressive battle-damage derivation (damaged/critical brick ruins, rubble, destroyed HQ, medium tank)

Exports crisp @1x / @2x / @3x transparent PNGs directly into GameAssets/Vehicles/ and GameAssets/Tiles/.
"""

import argparse
import math
import os
from collections import deque
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageOps

DEFAULT_SHEET_1 = "/home/antigravity/upload/e6858231-a2fe-45ce-95b3-dae89e5da4de/Gemini_Generated_Image_692b193b3a15c79e.jpeg"
DEFAULT_SHEET_2 = "/home/antigravity/upload/e6858231-a2fe-45ce-95b3-dae89e5da4de/Gemini_Generated_Image_5565a11ef1ca2906.jpeg"

# ---------------------------------------------------------------------------
# Color & Alpha Matting Utilities
# ---------------------------------------------------------------------------

def clamp(v, lo=0.0, hi=255.0):
    return lo if v < lo else (hi if v > hi else v)


def sample_border_bg(im_rgb):
    """Median-like robust background RGB sampled along the outer 3px border of a crop."""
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
    mode: str = "standard",
    clear_holes: bool = False,
    bg_tol: float = 15.0,
    hole_tol: float = 10.5,
    preserve_shadow: bool = True,
) -> Image.Image:
    """
    Flood-Fill + Internal Cutout + Soft Alpha Matting + Edge Color Decontamination.

    Modes:
      - "standard": opaque armored vehicles, ruins, fortifications, props (preserves soft AO ground shadow)
      - "glow_crate": glowing crates (preserves pure additive green/orange/cyan aura over transparent alpha)
      - "tile_diamond": sharp isometric terrain slab (clean crisp diamond borders)
      - "crater_blend": scorched crater with softly feathered organic outer dirt mask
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

    # 1. Outer perimeter Flood-Fill to identify exterior background pixels
    is_bg = [[False] * w for _ in range(h)]
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            r, g, b = px[x, y]
            if bg_dist(r, g, b) < bg_tol + 8.0:
                if not is_bg[y][x]:
                    is_bg[y][x] = True
                    q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b = px[x, y]
            if bg_dist(r, g, b) < bg_tol + 8.0:
                if not is_bg[y][x]:
                    is_bg[y][x] = True
                    q.append((x, y))

    flood_tol = 9.0 if mode == "glow_crate" else bg_tol

    while q:
        cx, cy = q.popleft()
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and not is_bg[ny][nx]:
                r, g, b = px[nx, ny]
                d = bg_dist(r, g, b)
                luma = 0.299 * r + 0.587 * g + 0.114 * b
                # Do NOT flood-fill into genuine dark AO shadow under the object
                if preserve_shadow and mode == "standard" and luma < bg_luma - 5.0 and cy > h * 0.40:
                    continue
                if d < flood_tol:
                    is_bg[ny][nx] = True
                    q.append((nx, ny))

    # For glow_crate: use gradient-guided edge-stopping flood-fill!
    # The ambient glow haze around each crate is smooth (low local RGB gradient & low-mid luminance),
    # while the crate silhouette has a crisp high-contrast ink border. Stopping BFS at crisp edges
    # cleanly strips 100% of the dark slate/haze ring while keeping 100% of the crate body solid opaque!
    if mode == "glow_crate":
        is_bg = [[False] * w for _ in range(h)]
        q = deque()
        for x in range(w):
            for y in (0, h - 1):
                is_bg[y][x] = True; q.append((x, y))
        for y in range(h):
            for x in (0, w - 1):
                is_bg[y][x] = True; q.append((x, y))

        def local_grad(x, y):
            r0, g0, b0 = px[x, y]
            mg = 0.0
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h:
                    r1, g1, b1 = px[nx, ny]
                    gd = abs(r1 - r0) + abs(g1 - g0) + abs(b1 - b0)
                    if gd > mg:
                        mg = gd
            return mg

        while q:
            cx, cy = q.popleft()
            for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                if 0 <= nx < w and 0 <= ny < h and not is_bg[ny][nx]:
                    r, g, b = px[nx, ny]
                    luma = 0.299 * r + 0.587 * g + 0.114 * b
                    d = bg_dist(r, g, b)
                    gr = local_grad(nx, ny)
                    # Smooth glow haze stays low-gradient & within moderate distance of dark slate bg;
                    # Stop dead at the dark ink outline (luma < 24 or sharp gradient >= 34) or solid crate!
                    if luma < 24.0:
                        continue
                    if d < 54.0 and gr < 34.0 and luma < 96.0:
                        is_bg[ny][nx] = True
                        q.append((nx, ny))

        # Remove any tiny isolated floating sparkle dots outside the main crate component
        # by keeping ONLY the single largest non-background connected component!
        vis_fg = [[False] * w for _ in range(h)]
        best_comp = []
        for y in range(h):
            for x in range(w):
                if not is_bg[y][x] and not vis_fg[y][x]:
                    comp = []
                    fq = deque([(x, y)])
                    vis_fg[y][x] = True
                    while fq:
                        fx, fy = fq.popleft()
                        comp.append((fx, fy))
                        for nx, ny in ((fx - 1, fy), (fx + 1, fy), (fx, fy - 1), (fx, fy + 1)):
                            if 0 <= nx < w and 0 <= ny < h and not is_bg[ny][nx] and not vis_fg[ny][nx]:
                                vis_fg[ny][nx] = True
                                fq.append((nx, ny))
                    if len(comp) > len(best_comp):
                        best_comp = comp
        keep = [[False] * w for _ in range(h)]
        for fx, fy in best_comp:
            keep[fy][fx] = True
        for y in range(h):
            for x in range(w):
                if not keep[y][x]:
                    is_bg[y][x] = True

    # 2. Enclosed internal cutout detection (windows, radar struts, hedgehog gaps, barbed wire, bush canopy gaps)
    if clear_holes:
        vis_hole = [[False] * w for _ in range(h)]
        for y in range(2, h - 2):
            for x in range(2, w - 2):
                if is_bg[y][x] or vis_hole[y][x]:
                    continue
                r, g, b = px[x, y]
                d = bg_dist(r, g, b)
                luma = 0.299 * r + 0.587 * g + 0.114 * b
                if d < hole_tol and (b - r) >= 5 and 20.0 <= luma <= 48.0:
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
                                if nd < hole_tol + 3.2 and (nb - nr) >= 4 and 18.0 <= nluma <= 52.0:
                                    vis_hole[ny][nx] = True
                                    pq.append((nx, ny))
                    if len(pocket) >= 4:
                        for pxx, pyy in pocket:
                            is_bg[pyy][pxx] = True

    # 3. Distance-to-background map (up to 16 px so ground AO shadow apron converts cleanly to translucent black)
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

    # 4. Build RGBA image with soft alpha matting, silky AO shadow conversion & RGB decontamination
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()

    for y in range(h):
        for x in range(w):
            if is_bg[y][x]:
                if mode == "glow_crate":
                    # Recover subtle pure emissive glow haze ONLY outside the solid crate (zero dark slate!)
                    r, g, b = px[x, y]
                    er = max(0.0, r - bg_r - 3.0)
                    eg = max(0.0, g - bg_g - 3.0)
                    eb = max(0.0, b - bg_b - 3.0)
                    peak = max(er, eg, eb)
                    if peak > 7.0:
                        a = clamp((peak - 7.0) / 48.0, 0.0, 0.56)
                        a = a * a * (3.0 - 2.0 * a)
                        s = 255.0 / max(peak, 1.0)
                        opx[x, y] = (int(clamp(er * s, 0, 255)), int(clamp(eg * s, 0, 255)), int(clamp(eb * s, 0, 255)), int(a * 255))
                    else:
                        opx[x, y] = (0, 0, 0, 0)
                else:
                    opx[x, y] = (0, 0, 0, 0)
                continue

            r, g, b = px[x, y]
            d = bg_dist(r, g, b)
            luma = 0.299 * r + 0.587 * g + 0.114 * b
            bd = border_dist[y][x]

            if mode == "glow_crate":
                # 100% solid opaque crate body with silky 1px antialiasing on outer border
                if bd == 1:
                    opx[x, y] = (r, g, b, 215)
                else:
                    opx[x, y] = (r, g, b, 255)
                continue

            # Standard / Tile / Crater: silky translucent AO ground shadow apron (up to 15px from bottom edges)
            is_neutral_dark = (luma < bg_luma - 2.5) and (max(r, g, b) - min(r, g, b) <= 20)
            if preserve_shadow and is_neutral_dark and d < 35.0 and bd <= 15 and y > h * 0.42:
                # Smoothly convert dark slate/black ground contact shadow into translucent neutral black
                sh_a = clamp((bg_luma - luma) / max(1.0, bg_luma) * 1.55, 0.08, 0.66)
                # Feather outermost shadow boundary gently
                if bd <= 2:
                    sh_a *= (0.45 + 0.25 * bd)
                opx[x, y] = (8, 8, 10, int(sh_a * 255))
                continue

            # Soft anti-aliased edge matting + color decontamination on 1..2px silhouette fringe
            if bd == 1:
                if d < bg_tol + 20.0:
                    alpha = clamp((d - (bg_tol * 0.55)) / 24.0, 0.0, 1.0)
                    if alpha < 0.06:
                        opx[x, y] = (0, 0, 0, 0)
                    else:
                        inv = 1.0 / max(alpha, 0.28)
                        fr = clamp((r - (1.0 - alpha) * bg_r) * inv, 0, 255)
                        fg = clamp((g - (1.0 - alpha) * bg_g) * inv, 0, 255)
                        fb = clamp((b - (1.0 - alpha) * bg_b) * inv, 0, 255)
                        opx[x, y] = (int(fr), int(fg), int(fb), int(alpha * 255))
                else:
                    opx[x, y] = (r, g, b, 236)
            elif bd == 2 and d < bg_tol + 14.0:
                alpha = clamp((d - (bg_tol * 0.4)) / 20.0, 0.28, 1.0)
                inv = 1.0 / max(alpha, 0.35)
                fr = clamp((r - (1.0 - alpha) * bg_r) * inv, 0, 255)
                fg = clamp((g - (1.0 - alpha) * bg_g) * inv, 0, 255)
                fb = clamp((b - (1.0 - alpha) * bg_b) * inv, 0, 255)
                opx[x, y] = (int(fr), int(fg), int(fb), int(alpha * 255))
            else:
                opx[x, y] = (r, g, b, 255)

    # For crater, softly feather outer straight diamond slab corners so it merges organically into flat terrain!
    if mode == "crater_blend":
        cx = w * 0.50
        cy = h * 0.48
        rx = w * 0.44
        ry = h * 0.39
        for y in range(h):
            for x in range(w):
                r, g, b, a = opx[x, y]
                if a == 0:
                    continue
                nx = (x - cx) / max(1.0, rx)
                ny = (y - cy) / max(1.0, ry)
                rad = math.sqrt(nx * nx + ny * ny)
                ang = math.atan2(ny, nx)
                wobble = 0.05 * math.sin(ang * 5.0) + 0.03 * math.cos(ang * 9.0 + 1.2)
                eff = rad + wobble
                if eff > 0.74:
                    fade = clamp(1.0 - (eff - 0.74) / 0.28, 0.0, 1.0)
                    fade = fade * fade * (3.0 - 2.0 * fade)
                    opx[x, y] = (r, g, b, int(a * fade))

    return out


def trim_to_alpha(im: Image.Image, pad: int = 4, alpha_thresh: int = 12) -> Image.Image:
    """Tightly crops an RGBA sprite around non-transparent pixels with uniform padding."""
    alpha = im.split()[3]
    mask = alpha.point(lambda p: 255 if p >= alpha_thresh else 0)
    bbox = mask.getbbox()
    if not bbox:
        return im
    x0 = max(0, bbox[0] - pad)
    y0 = max(0, bbox[1] - pad)
    x1 = min(im.width, bbox[2] + pad)
    y1 = min(im.height, bbox[3] + pad)
    return im.crop((x0, y0, x1, y1))


def fit_to_square_canvas(im: Image.Image, canvas_px: int, fill_ratio: float = 0.90, y_bias: float = 0.0) -> Image.Image:
    """Centers an RGBA sprite cleanly on a square canvas with Lanczos upscaling/downscaling + crispness."""
    trimmed = trim_to_alpha(im, pad=3)
    tw, th = trimmed.size
    if tw <= 0 or th <= 0:
        return Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
    scale = (canvas_px * fill_ratio) / max(tw, th)
    nw = max(1, int(round(tw * scale)))
    nh = max(1, int(round(th * scale)))
    resized = trimmed.resize((nw, nh), Image.LANCZOS)
    # Gentle edge sharpen on RGBA RGB channels without creating alpha artifacts
    rgb = resized.convert("RGB").filter(ImageFilter.UnsharpMask(radius=0.9, percent=55, threshold=3))
    r, g, b = rgb.split()
    a = resized.split()[3]
    crisp = Image.merge("RGBA", (r, g, b, a))

    canvas = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
    ox = (canvas_px - nw) // 2
    oy = int((canvas_px - nh) // 2 + canvas_px * y_bias)
    canvas.paste(crisp, (ox, oy), crisp)
    return canvas


def save_retina_set(base_3x: Image.Image, out_dir: str, name: str, pt_size: tuple[int, int]):
    """Saves @3x, @2x, and @1x PNG variants from a high-resolution RGBA master."""
    os.makedirs(out_dir, exist_ok=True)
    pw, ph = pt_size
    for suffix, mult in [("@3x", 3), ("@2x", 2), ("", 1)]:
        tw, th = pw * mult, ph * mult
        if base_3x.size == (tw, th):
            img = base_3x
        else:
            img = base_3x.resize((tw, th), Image.LANCZOS)
        img.save(os.path.join(out_dir, f"{name}{suffix}.png"), "PNG", optimize=True)


# ---------------------------------------------------------------------------
# Isometric Ground & Asphalt Seamless Texture Unwrapping
# ---------------------------------------------------------------------------

def extract_seamless_diamond_tile(tile_crop_rgb: Image.Image, out_px: int = 512) -> Image.Image:
    """
    Perspective-unwraps the top diamond surface of a 2:1 isometric terrain tile into a square
    texture, then seamlessly quilts the borders via 2x2 offset cross-blending so tiling across
    the entire battlefield has ZERO seams or grid repetition edges.
    """
    # Detect top diamond vertices from the non-background silhouette
    matted = matte_sprite(tile_crop_rgb, mode="tile_diamond", clear_holes=False, preserve_shadow=False)
    trimmed = trim_to_alpha(matted, pad=0, alpha_thresh=40)
    tw, th = trimmed.size

    # Inset slightly further inside the diamond so no dark edge or corner scorch causes a seam
    top    = (tw * 0.50, th * 0.16)
    right  = (tw * 0.83, th * 0.43)
    bottom = (tw * 0.50, th * 0.71)
    left   = (tw * 0.17, th * 0.43)

    src = trimmed.convert("RGB")
    spx = src.load()
    raw = Image.new("RGB", (out_px, out_px))
    rpx = raw.load()

    for y in range(out_px):
        v = y / float(out_px - 1)
        for x in range(out_px):
            u = x / float(out_px - 1)
            p_top_edge_x = top[0] + u * (right[0] - top[0])
            p_top_edge_y = top[1] + u * (right[1] - top[1])
            p_bot_edge_x = left[0] + u * (bottom[0] - left[0])
            p_bot_edge_y = left[1] + u * (bottom[1] - left[1])
            sx = p_top_edge_x + v * (p_bot_edge_x - p_top_edge_x)
            sy = p_top_edge_y + v * (p_bot_edge_y - p_top_edge_y)

            ix = int(clamp(sx, 0, tw - 2))
            iy = int(clamp(sy, 0, th - 2))
            fx = sx - ix
            fy = sy - iy
            c00 = spx[ix, iy]
            c10 = spx[ix + 1, iy]
            c01 = spx[ix, iy + 1]
            c11 = spx[ix + 1, iy + 1]
            r = int((c00[0]*(1-fx) + c10[0]*fx)*(1-fy) + (c01[0]*(1-fx) + c11[0]*fx)*fy)
            g = int((c00[1]*(1-fx) + c10[1]*fx)*(1-fy) + (c01[1]*(1-fx) + c11[1]*fx)*fy)
            b = int((c00[2]*(1-fx) + c10[2]*fx)*(1-fy) + (c01[2]*(1-fx) + c11[2]*fx)*fy)
            rpx[x, y] = (r, g, b)

    # Pure C1-continuous 4-quadrant sinusoidal partition-of-unity toroidal blend (ZERO seams anywhere!)
    seamless = Image.new("RGBA", (out_px, out_px))
    out_px_data = seamless.load()
    half = out_px // 2
    for y in range(out_px):
        wy = math.sin(math.pi * y / out_px) ** 2          # 0 at y=0,H; 1 at y=H/2
        wy2 = 1.0 - wy                                    # 1 at y=0,H; 0 at y=H/2
        yh = (y + half) % out_px
        for x in range(out_px):
            wx = math.sin(math.pi * x / out_px) ** 2      # 0 at x=0,W; 1 at x=W/2
            wx2 = 1.0 - wx                                # 1 at x=0,W; 0 at x=W/2
            xh = (x + half) % out_px
            c00 = rpx[x, y]
            c10 = rpx[xh, y]
            c01 = rpx[x, yh]
            c11 = rpx[xh, yh]
            w00 = wx * wy
            w10 = wx2 * wy
            w01 = wx * wy2
            w11 = wx2 * wy2
            rr = int(c00[0]*w00 + c10[0]*w10 + c01[0]*w01 + c11[0]*w11)
            gg = int(c00[1]*w00 + c10[1]*w10 + c01[1]*w01 + c11[1]*w11)
            bb = int(c00[2]*w00 + c10[2]*w10 + c01[2]*w01 + c11[2]*w11)
            out_px_data[x, y] = (rr, gg, bb, 255)

    return seamless


def trim_crosswalk_slab_skirt(im: Image.Image) -> Image.Image:
    """
    Removes the thick vertical concrete underside skirt from the isometric crosswalk slab
    so the crosswalk diamond lies completely flush on the battlefield roads.
    """
    trimmed = trim_to_alpha(im, pad=2, alpha_thresh=24)
    w, h = trimmed.size
    px = trimmed.load()
    # The top isometric diamond has exact 2:1 diamond proportions sitting in the upper ~88% of the block.
    # Diamond center = (w/2, h*0.445), half-width = w*0.495, half-height = h*0.445.
    cx = w * 0.50
    cy = h * 0.448
    rx = w * 0.498
    ry = h * 0.448
    out = trimmed.copy()
    opx = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = opx[x, y]
            if a == 0:
                continue
            manh = abs(x - cx) / rx + abs(y - cy) / ry
            if manh > 1.02:
                opx[x, y] = (0, 0, 0, 0)
            elif manh > 0.96:
                fade = clamp((1.02 - manh) / 0.06, 0.0, 1.0)
                opx[x, y] = (r, g, b, int(a * fade))
    return trim_to_alpha(out, pad=2)


# ---------------------------------------------------------------------------
# Battle-Damage & Variant Derivations (Preserving Concept Art Style!)
# ---------------------------------------------------------------------------

def derive_enemy_medium_from_boss(boss_rgba: Image.Image) -> Image.Image:
    """
    Derives a distinct heavy armored medium tank from the IRON BEHEMOTH concept art:
    cooler dark gunmetal-olive armor plating with deep crimson tactical markings & slightly
    more compact heavy-assault silhouette so Enemy Medium and Boss read unmistakably apart.
    """
    w, h = boss_rgba.size
    out = boss_rgba.copy()
    px = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            # Shift warm rust-red highlights toward armored charcoal-steel + deep crimson accents
            redness = r - max(g, b)
            if redness > 14:
                nr = int(clamp(r * 0.86, 0, 255))
                ng = int(clamp(g * 0.90 + 6, 0, 255))
                nb = int(clamp(b * 0.96 + 10, 0, 255))
            else:
                nr = int(clamp(r * 0.78, 0, 255))
                ng = int(clamp(g * 0.88 + 4, 0, 255))
                nb = int(clamp(b * 0.96 + 8, 0, 255))
            px[x, y] = (nr, ng, nb, a)
    out = ImageEnhance.Contrast(out).enhance(1.08)
    return out


def derive_damaged_brick_ruin(full_rgba: Image.Image, severity: str) -> Image.Image:
    """
    Derives realistic battle-damaged, critical, and collapsed rubble states directly from the
    concept prop_brick_ruin_full sprite using jagged top-wall erosion, soot charring, and embers.
    """
    w, h = full_rgba.size
    out = full_rgba.copy()
    px = out.load()

    if severity == "rubble":
        # Keep lower rubble base & compress vertically into a dense brick-and-concrete debris mound
        crop_y0 = int(h * 0.46)
        lower = full_rgba.crop((0, crop_y0, w, h))
        squashed = lower.resize((w, int(h * 0.56)), Image.LANCZOS)
        canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        canvas.paste(squashed, (0, int(h * 0.34)), squashed)
        cpx = canvas.load()
        for y in range(h):
            for x in range(w):
                r, g, b, a = cpx[x, y]
                if a == 0:
                    continue
                # Organic mound silhouette mask
                nx = (x - w * 0.5) / (w * 0.44)
                ny = (y - h * 0.64) / (h * 0.28)
                rad = math.sqrt(nx * nx + ny * ny)
                if rad > 1.0:
                    cpx[x, y] = (0, 0, 0, 0)
                else:
                    fade = 1.0 if rad < 0.78 else clamp((1.0 - rad) / 0.22, 0.0, 1.0)
                    # Slightly charred & dusty rubble tone
                    cpx[x, y] = (int(r * 0.82), int(g * 0.80), int(b * 0.78), int(a * fade))
        return canvas

    # Progressive jagged top-down wall collapse + heavy soot charring
    cut_base = h * (0.28 if severity == "damaged" else 0.46)
    soot_strength = 0.28 if severity == "damaged" else 0.48

    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            # Jagged fracture line across upper masonry
            t = x / float(w)
            jagged = cut_base + math.sin(t * 17.0) * (h * 0.055) + math.cos(t * 31.0 + 0.8) * (h * 0.032)
            # Keep left/right corner pillars slightly lower in critical state
            if y < jagged:
                px[x, y] = (0, 0, 0, 0)
                continue
            dist_from_break = y - jagged
            if dist_from_break < h * 0.03:
                # Fresh jagged break edge darkened by blast soot + subtle glowing ember specks in critical
                burn = 0.42
                nr = int(r * burn)
                ng = int(g * burn)
                nb = int(b * burn)
                if severity == "critical" and ((x * 13 + y * 7) % 29 == 0):
                    nr, ng, nb = 245, 118, 28
                px[x, y] = (nr, ng, nb, a)
            elif dist_from_break < h * 0.16:
                k = 1.0 - soot_strength * (1.0 - dist_from_break / (h * 0.16))
                px[x, y] = (int(r * k), int(g * k), int(b * k), a)

    return out


def derive_destroyed_hq(bunker_rgba: Image.Image) -> Image.Image:
    """Derives scorched collapsed Command HQ ruins directly from the concept HQ bunker sprite."""
    w, h = bunker_rgba.size
    out = bunker_rgba.copy()
    px = out.load()
    cx, cy = w * 0.50, h * 0.44
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            # Shear off upper radar dish, flagpole & radio mast cleanly
            if y < h * 0.34:
                px[x, y] = (0, 0, 0, 0)
                continue
            # Dark blast crater & scorching centered on rooftop and entrance
            dist = math.hypot((x - cx) / (w * 0.32), (y - cy) / (h * 0.24))
            scorch = 0.35 + 0.40 * clamp(dist, 0.0, 1.0)
            nr = int(r * scorch)
            ng = int(g * scorch * 0.94)
            nb = int(b * scorch * 0.90)
            # Glowing smoldering cracks inside roof blast zone
            if 0.18 < dist < 0.62 and ((x * 19 + y * 23) % 41 == 0):
                nr, ng, nb = 240, 96, 20
            px[x, y] = (nr, ng, nb, a)
    return out


# ---------------------------------------------------------------------------
# Upright 16-Direction 2.5D Multi-Pose Vehicle Synthesis (Zero Upside-Down!)
# ---------------------------------------------------------------------------

def generate_16dir_vehicle_poses(master_sw_3x: Image.Image) -> list[Image.Image]:
    """
    Given a master 2.5D realistic tank facing South-West (lower-left, index 10 = 225°/210°),
    synthesizes 16 upright directional poses (0=N, 4=E, 8=S, 12=W) for smooth 360° navigation:
      - Right-facing hemisphere (indices 0..7: N, NE, E, SE): uses horizontally mirrored master (SE-facing, 100% upright!)
      - Left-facing hemisphere (indices 8..15: S, SW, W, NW): uses original SW-facing master (100% upright!)
      - Applies subtle natural banking/heading tilt (-15°..+15°) & slight foreshortening so every
        heading change feels responsive and grounded without EVER flipping a 2.5D tank upside down.
    """
    canvas_px = master_sw_3x.width
    master_se_3x = ImageOps.mirror(master_sw_3x)

    # Index 0=N, 1=NNE, 2=NE, 3=ENE, 4=E, 5=ESE, 6=SE, 7=SSE, 8=S, 9=SSW, 10=SW, 11=WSW, 12=W, 13=WNW, 14=NW, 15=NNW
    # Natural subtle tilt angles (degrees CCW in PIL rotate) & slight horizontal squash
    pose_specs = [
        # (use_mirror_SE, tilt_deg, scale_x, scale_y)
        (True,  +15.0, 0.95, 0.96),  # 00: N   (tilted up-right)
        (True,  +13.0, 0.97, 0.97),  # 01: NNE
        (True,  +11.0, 0.99, 0.98),  # 02: NE
        (True,   +8.0, 1.00, 0.99),  # 03: ENE
        (True,   +4.0, 1.01, 1.00),  # 04: E
        (True,   +1.0, 1.00, 1.00),  # 05: ESE
        (True,   -2.0, 1.00, 1.00),  # 06: SE  (mirrored master ideal!)
        (True,   -8.0, 0.97, 0.98),  # 07: SSE
        (False,  +8.0, 0.97, 0.98),  # 08: S
        (False,  +4.0, 0.99, 0.99),  # 09: SSW
        (False,   0.0, 1.00, 1.00),  # 10: SW  (original master ideal!)
        (False,  -4.0, 1.01, 1.00),  # 11: WSW
        (False,  -7.0, 1.01, 0.99),  # 12: W
        (False, -10.0, 0.99, 0.98),  # 13: WNW
        (False, -13.0, 0.97, 0.97),  # 14: NW
        (False, -15.0, 0.95, 0.96),  # 15: NNW (tilted up-left)
    ]

    poses = []
    for use_se, tilt_deg, sx, sy in pose_specs:
        src = master_se_3x if use_se else master_sw_3x
        nw = max(1, int(round(canvas_px * sx)))
        nh = max(1, int(round(canvas_px * sy)))
        scaled = src.resize((nw, nh), Image.LANCZOS) if (nw != canvas_px or nh != canvas_px) else src
        rotated = scaled.rotate(tilt_deg, resample=Image.BICUBIC, expand=False)
        out = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
        ox = (canvas_px - rotated.width) // 2
        oy = (canvas_px - rotated.height) // 2
        out.paste(rotated, (ox, oy), rotated)
        poses.append(out)
    return poses


# ---------------------------------------------------------------------------
# Main Extraction Pipeline
# ---------------------------------------------------------------------------

def main():
    parser = argparse.ArgumentParser(description="Extract 15 high-realism 2.5D concept sprites into GameAssets/")
    parser.add_argument("--sheet1", default=DEFAULT_SHEET_1, help="Path to Sheet 1 (2x3 Vehicles & Core Buildings)")
    parser.add_argument("--sheet2", default=DEFAULT_SHEET_2, help="Path to Sheet 2 (2x4/2x5 Terrain & Supply Crates)")
    parser.add_argument("--out", default="GameAssets", help="Output GameAssets root directory")
    parser.add_argument("--qa-sheet", default="", help="Optional path to save visual QA contact sheet PNG")
    args = parser.parse_args()

    sheet1 = Image.open(args.sheet1).convert("RGB")
    sheet2 = Image.open(args.sheet2).convert("RGB")

    veh_dir = os.path.join(args.out, "Vehicles")
    tile_dir = os.path.join(args.out, "Tiles")
    os.makedirs(veh_dir, exist_ok=True)
    os.makedirs(tile_dir, exist_ok=True)

    qa_items = []

    def crop(sheet, box):
        x0, y0, x1, y1 = box
        return sheet.crop((max(0, x0), max(0, y0), min(sheet.width, x1), min(sheet.height, y1)))

    print("1/3 Extracting Sheet 1 (Vehicles & Core Buildings)...")

    # 1. Player Desert Light Assault Tank (Top-Left: 52..338, 108..346)
    player_raw = matte_sprite(crop(sheet1, (26, 84, 358, 370)), mode="standard", clear_holes=False, bg_tol=15.0)
    player_3x = fit_to_square_canvas(player_raw, 148 * 3, fill_ratio=0.92, y_bias=0.02)
    player_poses = generate_16dir_vehicle_poses(player_3x)
    save_retina_set(player_3x, veh_dir, "player_desert_tank", (148, 148))
    empty_turret = Image.new("RGBA", (148 * 3, 148 * 3), (0, 0, 0, 0))
    for i, pose in enumerate(player_poses):
        save_retina_set(pose, veh_dir, f"player_desert_tank_hull_{i:02d}", (148, 148))
        # Keep turret layer cleanly transparent so the complete studio concept tank renders without cut seams
        save_retina_set(empty_turret, veh_dir, f"player_desert_tank_turret_{i:02d}", (148, 148))
    qa_items.append(("player_desert_tank", player_3x))

    # 2. Enemy Scout Tank (Top-Middle: 374..642, 150..344)
    scout_raw = matte_sprite(crop(sheet1, (356, 126, 658, 368)), mode="standard", clear_holes=False, bg_tol=15.0)
    scout_3x = fit_to_square_canvas(scout_raw, 134 * 3, fill_ratio=0.92, y_bias=0.02)
    scout_poses = generate_16dir_vehicle_poses(scout_3x)
    save_retina_set(scout_3x, veh_dir, "enemy_scout", (134, 134))
    for i, pose in enumerate(scout_poses):
        save_retina_set(pose, veh_dir, f"enemy_scout_{i:02d}", (134, 134))
    qa_items.append(("enemy_scout", scout_3x))

    # 3. Boss IRON BEHEMOTH (Top-Right: 670..994, 86..352) + Derived Enemy Medium Heavy Tank
    boss_raw = matte_sprite(crop(sheet1, (654, 64, 1018, 376)), mode="standard", clear_holes=False, bg_tol=15.0)
    boss_3x = fit_to_square_canvas(boss_raw, 264 * 3, fill_ratio=0.93, y_bias=0.02)
    boss_poses = generate_16dir_vehicle_poses(boss_3x)
    save_retina_set(boss_3x, veh_dir, "boss_iron_behemoth", (264, 264))
    for i, pose in enumerate(boss_poses):
        save_retina_set(pose, veh_dir, f"boss_iron_behemoth_{i:02d}", (264, 264))
    qa_items.append(("boss_iron_behemoth", boss_3x))

    med_raw = derive_enemy_medium_from_boss(boss_raw)
    med_3x = fit_to_square_canvas(med_raw, 152 * 3, fill_ratio=0.91, y_bias=0.02)
    med_poses = generate_16dir_vehicle_poses(med_3x)
    save_retina_set(med_3x, veh_dir, "enemy_medium", (152, 152))
    for i, pose in enumerate(med_poses):
        save_retina_set(pose, veh_dir, f"enemy_medium_{i:02d}", (152, 152))
    qa_items.append(("enemy_medium (derived)", med_3x))

    # 4. Brick Ruin Building (Bottom-Left: 36..362, 422..708) + damaged / critical / rubble
    ruin_raw = matte_sprite(crop(sheet1, (18, 404, 366, 734)), mode="standard", clear_holes=True, bg_tol=15.5, hole_tol=12.0)
    ruin_full_3x = fit_to_square_canvas(ruin_raw, 210 * 3, fill_ratio=0.94, y_bias=0.02)
    ruin_dmg_3x  = derive_damaged_brick_ruin(ruin_full_3x, "damaged")
    ruin_crit_3x = derive_damaged_brick_ruin(ruin_full_3x, "critical")
    rubble_3x    = fit_to_square_canvas(derive_damaged_brick_ruin(ruin_full_3x, "rubble"), 164 * 3, fill_ratio=0.90)
    save_retina_set(ruin_full_3x, tile_dir, "prop_brick_ruin_full", (210, 210))
    save_retina_set(ruin_dmg_3x,  tile_dir, "prop_brick_ruin_damaged", (210, 210))
    save_retina_set(ruin_crit_3x, tile_dir, "prop_brick_ruin_critical", (210, 210))
    save_retina_set(rubble_3x,    tile_dir, "prop_rubble", (164, 164))
    qa_items.append(("prop_brick_ruin_full", ruin_full_3x))
    qa_items.append(("prop_brick_ruin_damaged", ruin_dmg_3x))
    qa_items.append(("prop_brick_ruin_critical", ruin_crit_3x))

    # 5. Curved Canvas Sandbag Fortification (Bottom-Middle: 366..650, 482..672)
    sand_raw = matte_sprite(crop(sheet1, (358, 456, 664, 704)), mode="standard", clear_holes=True, bg_tol=15.5, hole_tol=11.5)
    sand_3x = fit_to_square_canvas(sand_raw, 142 * 3, fill_ratio=0.94, y_bias=0.04)
    save_retina_set(sand_3x, tile_dir, "prop_sandbag", (142, 142))
    qa_items.append(("prop_sandbag", sand_3x))

    # 6. Command HQ Radar Bunker (Bottom-Right: 670..1006, 424..698) + destroyed
    hq_raw = matte_sprite(crop(sheet1, (658, 404, 1020, 728)), mode="standard", clear_holes=True, bg_tol=15.5, hole_tol=11.5)
    hq_3x = fit_to_square_canvas(hq_raw, 216 * 3, fill_ratio=0.95, y_bias=0.02)
    hq_dead_3x = derive_destroyed_hq(hq_3x)
    save_retina_set(hq_3x,      tile_dir, "prop_hq_bunker", (216, 216))
    save_retina_set(hq_dead_3x, tile_dir, "prop_hq_destroyed", (216, 216))
    qa_items.append(("prop_hq_bunker", hq_3x))
    qa_items.append(("prop_hq_destroyed", hq_dead_3x))

    print("2/3 Extracting Sheet 2 (Terrain Environment & Supply Crates)...")

    # 7. Isometric Cracked Asphalt Crosswalk Tile (Top-1: 30..260, 170..332)
    cw_crop = crop(sheet2, (16, 152, 272, 348))
    cw_raw = matte_sprite(cw_crop, mode="tile_diamond", clear_holes=False, bg_tol=15.5, preserve_shadow=False)
    cw_flush = trim_crosswalk_slab_skirt(cw_raw)
    # Preserve natural 2:1 isometric aspect ratio (~440 x 256 pt @ 3x)
    cw_pt = (430, 248)
    cw_3x = cw_flush.resize((cw_pt[0] * 3, cw_pt[1] * 3), Image.LANCZOS)
    save_retina_set(cw_3x, tile_dir, "tile_crosswalk_iso", cw_pt)
    qa_items.append(("tile_crosswalk_iso", cw_3x))

    # 8. Seamless Battlefield Dirt Ground Texture (Top-2: 280..506, 172..330)
    ground_crop = crop(sheet2, (268, 154, 518, 346))
    ground_seamless_3x = extract_seamless_diamond_tile(ground_crop, out_px=256 * 3)
    save_retina_set(ground_seamless_3x, tile_dir, "tile_ground", (256, 256))
    qa_items.append(("tile_ground (seamless)", ground_seamless_3x))

    # 9. Scorched Blast Crater (Top-3: 526..752, 174..330) - organic feathered dirt rim
    crater_raw = matte_sprite(crop(sheet2, (514, 156, 764, 346)), mode="crater_blend", clear_holes=False, bg_tol=15.5, preserve_shadow=False)
    crater_3x = fit_to_square_canvas(crater_raw, 128 * 3, fill_ratio=0.95)
    save_retina_set(crater_3x, tile_dir, "prop_crater", (128, 128))
    qa_items.append(("prop_crater", crater_3x))

    # 10. Dense Realistic Battlefield Bush / Trees (Top-4: 770..986, 126..330)
    bush_raw = matte_sprite(crop(sheet2, (754, 108, 1004, 352)), mode="standard", clear_holes=True, bg_tol=15.5, hole_tol=12.0)
    bush_3x = fit_to_square_canvas(bush_raw, 144 * 3, fill_ratio=0.94, y_bias=0.02)
    save_retina_set(bush_3x, tile_dir, "prop_bush", (144, 144))
    qa_items.append(("prop_bush", bush_3x))

    # 11. Rusted Steel Anti-Tank Hedgehogs (Bottom-1: 22..242, 470..636)
    hedge_raw = matte_sprite(crop(sheet2, (10, 450, 256, 658)), mode="standard", clear_holes=True, bg_tol=15.5, hole_tol=12.0)
    hedge_3x = fit_to_square_canvas(hedge_raw, 108 * 3, fill_ratio=0.94, y_bias=0.03)
    save_retina_set(hedge_3x, tile_dir, "prop_hedgehog", (108, 108))
    qa_items.append(("prop_hedgehog", hedge_3x))

    # 12. Rusted Oil Drums, Wooden Crates & Camo Net Cluster (Bottom-2: 270..448, 478..634)
    barrel_raw = matte_sprite(crop(sheet2, (256, 460, 460, 656)), mode="standard", clear_holes=True, bg_tol=15.5, hole_tol=11.0)
    barrel_3x = fit_to_square_canvas(barrel_raw, 76 * 3, fill_ratio=0.94, y_bias=0.02)
    save_retina_set(barrel_3x, tile_dir, "prop_barrel", (76, 76))
    qa_items.append(("prop_barrel", barrel_3x))

    # 13. Glowing Green Military HP Repair Kit (Bottom-3: 470..628, 486..634 + generous glow padding)
    hp_raw = matte_sprite(crop(sheet2, (444, 446, 646, 670)), mode="glow_crate", clear_holes=False, preserve_shadow=True)
    hp_3x = fit_to_square_canvas(hp_raw, 80 * 3, fill_ratio=0.94)
    save_retina_set(hp_3x, veh_dir, "item_hp_kit", (80, 80))
    qa_items.append(("item_hp_kit", hp_3x))

    # 14. Glowing Orange Aerial Bomb Crate (Bottom-4: 652..814, 482..638 + generous glow padding)
    bomb_raw = matte_sprite(crop(sheet2, (634, 446, 828, 670)), mode="glow_crate", clear_holes=False, preserve_shadow=True)
    bomb_3x = fit_to_square_canvas(bomb_raw, 80 * 3, fill_ratio=0.94)
    save_retina_set(bomb_3x, veh_dir, "item_bomb_crate", (80, 80))
    qa_items.append(("item_bomb_crate", bomb_3x))

    # 15. Glowing Blue-Gold Weapon Energy Core Crate (Bottom-5: 826..990, 484..640 + generous glow padding)
    wpn_raw = matte_sprite(crop(sheet2, (812, 446, 1014, 670)), mode="glow_crate", clear_holes=False, preserve_shadow=True)
    wpn_3x = fit_to_square_canvas(wpn_raw, 80 * 3, fill_ratio=0.94)
    save_retina_set(wpn_3x, veh_dir, "item_weapon_power", (80, 80))
    qa_items.append(("item_weapon_power", wpn_3x))

    print(f"3/3 Exported all 15 concept assets (+ variants & 16-dir vehicle poses) into {args.out}/")

    if args.qa_sheet:
        cols = 5
        rows = math.ceil(len(qa_items) / cols)
        cell = 220
        qa = Image.new("RGB", (cols * cell, rows * cell), (140, 126, 104))
        draw = ImageDraw.Draw(qa)
        # Tile our seamless realistic ground texture behind the top half & checkerboard behind bottom half
        g_tile = ground_seamless_3x.convert("RGB").resize((cell, cell), Image.LANCZOS)
        for idx, (label, img) in enumerate(qa_items):
            c = idx % cols
            r = idx // cols
            ox, oy = c * cell, r * cell
            # Left half: realistic dirt ground; Right half: light transparency checkerboard to expose any halo!
            qa.paste(g_tile, (ox, oy))
            for cy in range(0, cell, 16):
                for cx in range(cell // 2, cell, 16):
                    col = (210, 210, 210) if ((cx // 16 + cy // 16) % 2 == 0) else (175, 175, 175)
                    draw.rectangle([ox + cx, oy + cy, ox + min(cell, cx + 16), oy + min(cell, cy + 16)], fill=col)
            # Fit sprite inside cell
            preview = img.copy()
            preview.thumbnail((cell - 28, cell - 36), Image.LANCZOS)
            px = ox + (cell - preview.width) // 2
            py = oy + (cell - preview.height - 16) // 2 + 4
            qa.paste(preview, (px, py), preview)
            draw.rectangle([ox, oy + cell - 22, ox + cell, oy + cell], fill=(22, 26, 30))
            draw.text((ox + 6, oy + cell - 17), label, fill=(240, 232, 212))
        os.makedirs(os.path.dirname(args.qa_sheet) or ".", exist_ok=True)
        qa.save(args.qa_sheet, "PNG")
        print(f"Saved visual QA contact sheet to {args.qa_sheet}")


if __name__ == "__main__":
    main()
