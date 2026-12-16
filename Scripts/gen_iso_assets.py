#!/usr/bin/env python3
"""
Build #4 High-Detail 2.5D Painterly Realistic Military Tactical Isometric Renderer.
- Strict 35.264° orthographic isometric projection (all 45° rotated structures align to ±30° axes)
- Upgraded Large Bombed-Out Masonry Ruins (210x210): concrete plinth, arched windows, exposed rusty rebar, brick rubble
- Upgraded Military Canvas Sandbag Emplacement: khaki/olive sacks, stitched seams, tied knots, wooden stakes & barbed wire
- Upgraded Command HQ Fortress (216x216): tiered concrete base, blast steel door, sandbag apron, eagle crest, war flag & radar
- New Weapon Power Core Crate (`item_weapon_power`): glowing blue-gold plasma energy core
- Enlarged 1.6x 16-direction vehicles, Boss, crates, and 6-frame billowing smoke/flame explosions
"""
import math
import os
import random
from PIL import Image, ImageChops, ImageDraw, ImageFilter

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
VEHICLES_DIR = os.path.join(REPO, "GameAssets", "Vehicles")
TILES_DIR = os.path.join(REPO, "GameAssets", "Tiles")
APPICON_PATH = os.path.join(
    REPO, "LYGameTank", "Resources", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png"
)

os.makedirs(VEHICLES_DIR, exist_ok=True)
os.makedirs(TILES_DIR, exist_ok=True)

# Heavy-Impasto Realistic Military Palette
OLIVE = (76, 92, 62)
OLIVE_DARK = (48, 58, 40)
KHAKI = (138, 126, 94)
KHAKI_DARK = (96, 86, 62)
STEEL = (68, 78, 86)
STEEL_DARK = (32, 37, 42)
STEEL_BRIGHT = (138, 152, 162)
BRICK_LIT = (172, 86, 52)
BRICK_MID = (138, 66, 40)
BRICK_DARK = (90, 42, 26)
DESERT = (182, 154, 108)
DESERT_LIT = (212, 186, 138)
DESERT_DARK = (124, 100, 68)
ORANGE = (232, 84, 6)
ORANGE_GLOW = (255, 178, 44)
CRIMSON = (188, 38, 32)
CHARCOAL = (40, 43, 48)
MED_GREEN = (46, 182, 86)
PLASMA_BLUE = (42, 186, 255)
PLASMA_CORE = (186, 242, 255)
GOLD = (238, 192, 58)
CONCRETE = (148, 144, 134)
CONCRETE_DARK = (96, 93, 86)
WOOD = (112, 78, 50)
RUST = (146, 66, 34)
WHITE = (244, 240, 230)
INK_DARK = (18, 19, 22, 255)

# TRUE Isometric Orthographic Projection (35.264° -> ±30° axes)
CAM_PITCH = math.asin(math.tan(math.radians(30.0)))
COS_P = math.cos(CAM_PITCH)
SIN_P = math.sin(CAM_PITCH)

_raw_light = (-0.62, -0.35, 0.70)
_ll = math.sqrt(sum(c * c for c in _raw_light))
LIGHT_DIR = tuple(c / _ll for c in _raw_light)


def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def v_dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def v_norm(a):
    l = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])
    return (a[0] / l, a[1] / l, a[2] / l) if l > 1e-6 else (0.0, 0.0, 1.0)


def rot_z(pt, yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    return (pt[0] * c - pt[1] * s, pt[0] * s + pt[1] * c, pt[2])


def project(pt, cx, cy, scale):
    sx = cx + pt[0] * scale
    sy = cy - (pt[1] * SIN_P + pt[2] * COS_P) * scale
    depth = -pt[1] * COS_P + pt[2] * SIN_P
    return (sx, sy), depth


def make_painterly_noise_tile(size=256, seed=11):
    rng = random.Random(seed)
    img = Image.new("L", (size, size), 128)
    d = ImageDraw.Draw(img)
    for _ in range(280):
        x = rng.randint(-16, size)
        y = rng.randint(-16, size)
        rw = rng.randint(8, 30)
        rh = rng.randint(4, 18)
        d.ellipse([x, y, x + rw, y + rh], fill=rng.randint(96, 162))
    img = img.filter(ImageFilter.GaussianBlur(radius=3.0))
    d = ImageDraw.Draw(img)
    for _ in range(220):
        x = rng.randint(0, size - 1)
        y = rng.randint(0, size - 1)
        ang = rng.uniform(0, math.tau)
        ln = rng.uniform(4, 18)
        d.line([(x, y), (x + math.cos(ang) * ln, y + math.sin(ang) * ln)], fill=rng.choice([76, 86, 178, 192]), width=1)
    for _ in range(900):
        d.point((rng.randint(0, size - 1), rng.randint(0, size - 1)), fill=rng.randint(84, 174))
    return img


NOISE_TILE = make_painterly_noise_tile(256, seed=42)


def shade_rgb(base_rgb, normal, emissive=False):
    if emissive:
        return base_rgb
    ndotl = v_dot(normal, LIGHT_DIR)
    if ndotl > 0.0:
        f = 0.56 + 0.56 * ndotl
        r = int(min(255, base_rgb[0] * f + 10 * ndotl))
        g = int(min(255, base_rgb[1] * f + 6 * ndotl))
        b = int(min(255, base_rgb[2] * f - 4 * ndotl))
    else:
        f = max(0.32, 0.56 + 0.24 * ndotl)
        r = int(max(0, base_rgb[0] * f - 6))
        g = int(max(0, base_rgb[1] * f - 4))
        b = int(min(255, base_rgb[2] * f + 6))
    return (max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))


def lerp_pt(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def bilerp_quad(p0, p1, p2, p3, u, v):
    top = lerp_pt(p0, p1, u)
    bot = lerp_pt(p3, p2, u)
    return lerp_pt(top, bot, v)


def apply_variable_ink_outline(img, thickness=3):
    alpha = img.split()[3]
    base_dil = alpha.filter(ImageFilter.MaxFilter(size=thickness * 2 + 1))
    shifted = ImageChops.offset(base_dil, max(1, thickness // 2), max(1, thickness // 2))
    combined = ImageChops.lighter(base_dil, shifted).filter(ImageFilter.GaussianBlur(radius=0.6))

    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(Image.new("RGBA", img.size, INK_DARK), (0, 0), mask=combined)
    out.alpha_composite(img)
    return out


class PainterlyMeshBuilder:
    def __init__(self, yaw=0.0):
        self.yaw = yaw
        self.faces = []
        self.shadow_polys = []
        self.ao_polys = []
        self.rebar_lines = []  # (p0_3d, p1_3d, color, width)

    def add_box(
        self, x0, x1, y0, y1, z0, z1,
        color, top_color=None, front_color=None,
        style="metal", cast_shadow=True, emissive=False, seed=0
    ):
        v = [
            (x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
            (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1),
        ]
        w = [rot_z(p, self.yaw) for p in v]

        if cast_shadow and z1 > 0.04:
            if z0 < 0.14:
                self.ao_polys.append([(p[0], p[1], 0.0) for p in w[0:4]])
            self.shadow_polys.append([(p[0] + p[2] * 0.56, p[1] - p[2] * 0.34, 0.0) for p in w[4:8]])

        box_faces = [
            ([w[4], w[5], w[6], w[7]], top_color or color, "top_" + style),
            ([w[0], w[1], w[5], w[4]], color, style),
            ([w[2], w[3], w[7], w[6]], front_color or color, style),
            ([w[1], w[2], w[6], w[5]], color, style),
            ([w[3], w[0], w[4], w[7]], color, style),
        ]
        for fi, (pts, col, fstyle) in enumerate(box_faces):
            n = v_norm(v_cross(v_sub(pts[1], pts[0]), v_sub(pts[2], pts[0])))
            if v_dot(n, (0.0, -COS_P, SIN_P)) <= -0.04:
                continue
            self.faces.append((pts, n, col, fstyle, emissive, seed + fi * 17))

    def add_sloped_box(
        self, x0, x1, y0, y1, z0, z1_back, z1_front,
        color, top_color=None, style="metal", cast_shadow=True, seed=0
    ):
        v = [
            (x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
            (x0, y0, z1_back), (x1, y0, z1_back), (x1, y1, z1_front), (x0, y1, z1_front),
        ]
        w = [rot_z(p, self.yaw) for p in v]
        if cast_shadow:
            self.shadow_polys.append([(p[0] + p[2] * 0.56, p[1] - p[2] * 0.34, 0.0) for p in w[4:8]])
        box_faces = [
            ([w[4], w[5], w[6], w[7]], top_color or color, "top_" + style),
            ([w[0], w[1], w[5], w[4]], color, style),
            ([w[2], w[3], w[7], w[6]], color, style),
            ([w[1], w[2], w[6], w[5]], color, style),
            ([w[3], w[0], w[4], w[7]], color, style),
        ]
        for fi, (pts, col, fstyle) in enumerate(box_faces):
            n = v_norm(v_cross(v_sub(pts[1], pts[0]), v_sub(pts[2], pts[0])))
            if v_dot(n, (0.0, -COS_P, SIN_P)) <= -0.04:
                continue
            self.faces.append((pts, n, col, fstyle, False, seed + fi * 19))

    def add_rebar(self, p0, p1, color=(136, 62, 34), width=3):
        self.rebar_lines.append((rot_z(p0, self.yaw), rot_z(p1, self.yaw), color, width))

    def render(self, width, height, scale, center_y_ratio=0.62, draw_shadows=True, outer_ink=4, ground_rubble=False):
        cx = width * 0.5
        cy = height * center_y_ratio

        shadow_canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        if draw_shadows:
            if self.shadow_polys:
                cast_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
                cd = ImageDraw.Draw(cast_layer)
                for poly in self.shadow_polys:
                    cd.polygon([project(p, cx, cy, scale)[0] for p in poly], fill=(10, 12, 14, 96))
                cast_layer = cast_layer.filter(ImageFilter.GaussianBlur(radius=max(3, width * 0.022)))
                shadow_canvas.alpha_composite(cast_layer)
            if self.ao_polys:
                ao_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
                ad = ImageDraw.Draw(ao_layer)
                for poly in self.ao_polys:
                    ad.polygon([project(p, cx, cy, scale)[0] for p in poly], fill=(0, 0, 0, 125))
                ao_layer = ao_layer.filter(ImageFilter.GaussianBlur(radius=max(2, width * 0.012)))
                shadow_canvas.alpha_composite(ao_layer)

        # Optional scattered perimeter brick/concrete rubble at ground level
        if ground_rubble:
            rd = ImageDraw.Draw(shadow_canvas)
            rng = random.Random(309)
            for _ in range(28):
                ang = rng.uniform(0, math.tau)
                rad = rng.uniform(0.62, 0.88)
                pt3 = (math.cos(ang) * rad, math.sin(ang) * rad, 0.0)
                sx, sy = project(pt3, cx, cy, scale)[0]
                bw = rng.uniform(4, 11)
                bh = rng.uniform(3, 7)
                col = rng.choice([BRICK_LIT, BRICK_MID, BRICK_DARK, CONCRETE, CONCRETE_DARK])
                rd.rectangle([sx - bw, sy - bh, sx + bw, sy + bh], fill=col + (240,), outline=(22, 18, 16, 220), width=1)

        obj_canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))

        sortable = []
        for pts, normal, col, style, emissive, seed in self.faces:
            proj_pts = []
            depth_sum = 0.0
            z_sum = 0.0
            for p in pts:
                p2, dep = project(p, cx, cy, scale)
                proj_pts.append(p2)
                depth_sum += dep
                z_sum += p[2]
            avg_depth = depth_sum / len(pts) + (z_sum / len(pts)) * 0.075
            sortable.append((avg_depth, proj_pts, normal, col, style, emissive, seed))

        sortable.sort(key=lambda item: item[0])
        ink_w = max(1, width // 220)

        for _, proj_pts, normal, col, style, emissive, seed in sortable:
            self._paint_face(obj_canvas, proj_pts, normal, col, style, emissive, seed, ink_w)

        # Draw exposed rusty steel rebar jutting out of ruined walls
        if self.rebar_lines:
            rd = ImageDraw.Draw(obj_canvas)
            for p0, p1, col, rw in self.rebar_lines:
                s0 = project(p0, cx, cy, scale)[0]
                s1 = project(p1, cx, cy, scale)[0]
                rd.line([s0, s1], fill=(20, 18, 16, 240), width=rw + 2)
                rd.line([s0, s1], fill=col + (255,), width=rw)

        if outer_ink > 0:
            obj_canvas = apply_variable_ink_outline(obj_canvas, thickness=outer_ink)

        shadow_canvas.alpha_composite(obj_canvas)
        return shadow_canvas

    def _paint_face(self, canvas, pts, normal, base_rgb, style, emissive, seed, ink_w):
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        x0 = max(0, int(math.floor(min(xs))) - 2)
        y0 = max(0, int(math.floor(min(ys))) - 2)
        x1 = min(canvas.width, int(math.ceil(max(xs))) + 2)
        y1 = min(canvas.height, int(math.ceil(max(ys))) + 2)
        bw, bh = x1 - x0, y1 - y0
        if bw <= 1 or bh <= 1:
            return

        local_pts = [(p[0] - x0, p[1] - y0) for p in pts]
        lit_rgb = shade_rgb(base_rgb, normal, emissive=emissive)

        mask = Image.new("L", (bw, bh), 0)
        ImageDraw.Draw(mask).polygon(local_pts, fill=255)

        patch = Image.new("RGBA", (bw, bh), lit_rgb + (255,))
        pd = ImageDraw.Draw(patch)
        if not emissive and bh > 4:
            steps = min(16, max(4, bh // 4))
            for s in range(steps):
                t = s / max(1, steps - 1)
                sy0 = int(bh * s / steps)
                sy1 = int(bh * (s + 1) / steps) + 1
                mod = 1.12 - 0.28 * t
                c = (
                    max(0, min(255, int(lit_rgb[0] * mod))),
                    max(0, min(255, int(lit_rgb[1] * mod))),
                    max(0, min(255, int(lit_rgb[2] * mod))),
                    255,
                )
                pd.rectangle([0, sy0, bw, sy1], fill=c)

            ox = (seed * 37) % (NOISE_TILE.width - min(bw, NOISE_TILE.width - 1))
            oy = (seed * 53) % (NOISE_TILE.height - min(bh, NOISE_TILE.height - 1))
            crop_n = NOISE_TILE.crop((ox, oy, ox + min(bw, NOISE_TILE.width - ox), oy + min(bh, NOISE_TILE.height - oy)))
            if crop_n.size != (bw, bh):
                crop_n = crop_n.resize((bw, bh), Image.Resampling.BILINEAR)
            n_rgb = Image.merge("RGBA", (crop_n, crop_n, crop_n, Image.new("L", (bw, bh), 255)))
            mult = ImageChops.multiply(patch, n_rgb)
            tex_strength = 0.46 if ("brick" in style or "concrete" in style) else 0.30
            patch = Image.blend(patch, mult, tex_strength)
            pd = ImageDraw.Draw(patch)

            if (style == "brick" or style == "brick_window") and len(local_pts) == 4:
                self._paint_brick_courses(pd, local_pts, lit_rgb, seed, has_window=(style == "brick_window"))
            elif style == "blast_door" and len(local_pts) == 4:
                self._paint_blast_door(pd, local_pts)
            elif style == "concrete" and len(local_pts) == 4:
                self._paint_concrete_seams(pd, local_pts, lit_rgb, seed)
            elif style == "top_metal" and len(local_pts) == 4 and bw > 20 and bh > 16:
                self._paint_armor_rivets(pd, local_pts, lit_rgb)

        canvas.paste(patch, (x0, y0), mask=mask)

        cd = ImageDraw.Draw(canvas)
        cd.line(pts + [pts[0]], fill=(20, 22, 26, 215), width=ink_w)
        if not emissive and len(pts) >= 4:
            rim_col = (
                min(255, int(lit_rgb[0] * 1.38 + 26)),
                min(255, int(lit_rgb[1] * 1.38 + 24)),
                min(255, int(lit_rgb[2] * 1.34 + 18)),
                215,
            )
            if style.startswith("top_"):
                cd.line([pts[0], pts[3], pts[2]], fill=rim_col, width=max(1, ink_w))
            else:
                cd.line([pts[2], pts[3]], fill=rim_col, width=max(1, ink_w))

    def _paint_brick_courses(self, d, pts, base_rgb, seed, has_window=False):
        p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
        mortar = (40, 32, 28, 255)
        rng = random.Random(seed)
        rows = 7
        cols = 5
        for r in range(rows):
            v0, v1 = r / rows, (r + 1) / rows
            offset = 0.5 / cols if (r % 2 == 1) else 0.0
            for c in range(-1, cols + 1):
                u0 = max(0.0, min(1.0, c / cols + offset))
                u1 = max(0.0, min(1.0, (c + 1) / cols + offset))
                if u1 - u0 < 0.03:
                    continue
                delta = rng.randint(-22, 22)
                # Subtle scorched darkening near top fractured brick rows
                soot = -24 if r == 0 else (-10 if r == 1 else 0)
                bc = (
                    max(18, min(255, base_rgb[0] + delta + soot)),
                    max(14, min(255, base_rgb[1] + delta // 2 + soot)),
                    max(12, min(255, base_rgb[2] + delta // 2 + soot)),
                    255,
                )
                q = [
                    bilerp_quad(p3, p2, p1, p0, u0, v0),
                    bilerp_quad(p3, p2, p1, p0, u1, v0),
                    bilerp_quad(p3, p2, p1, p0, u1, v1),
                    bilerp_quad(p3, p2, p1, p0, u0, v1),
                ]
                d.polygon(q, fill=bc, outline=mortar)

        # Recessed arched/shattered urban window cavity + stone sill & lintel!
        if has_window:
            for wu0, wu1 in [(0.16, 0.42), (0.58, 0.84)]:
                # Dark shattered window opening
                wq = [
                    bilerp_quad(p3, p2, p1, p0, wu0, 0.24),
                    bilerp_quad(p3, p2, p1, p0, wu1, 0.24),
                    bilerp_quad(p3, p2, p1, p0, wu1, 0.66),
                    bilerp_quad(p3, p2, p1, p0, wu0, 0.66),
                ]
                d.polygon(wq, fill=(22, 18, 17, 255), outline=(46, 38, 34, 255))
                # Concrete lintel above window
                lq = [
                    bilerp_quad(p3, p2, p1, p0, wu0 - 0.03, 0.16),
                    bilerp_quad(p3, p2, p1, p0, wu1 + 0.03, 0.16),
                    bilerp_quad(p3, p2, p1, p0, wu1 + 0.03, 0.24),
                    bilerp_quad(p3, p2, p1, p0, wu0 - 0.03, 0.24),
                ]
                d.polygon(lq, fill=(138, 134, 126, 255), outline=(28, 26, 24, 255))
                # Concrete sill below window
                sq = [
                    bilerp_quad(p3, p2, p1, p0, wu0 - 0.03, 0.66),
                    bilerp_quad(p3, p2, p1, p0, wu1 + 0.03, 0.66),
                    bilerp_quad(p3, p2, p1, p0, wu1 + 0.03, 0.74),
                    bilerp_quad(p3, p2, p1, p0, wu0 - 0.03, 0.74),
                ]
                d.polygon(sq, fill=(146, 142, 132, 255), outline=(28, 26, 24, 255))
                # Broken vertical iron window bar
                b_top = bilerp_quad(p3, p2, p1, p0, (wu0 + wu1) * 0.5, 0.24)
                b_bot = bilerp_quad(p3, p2, p1, p0, (wu0 + wu1) * 0.5, 0.54)
                d.line([b_top, b_bot], fill=(82, 74, 68, 255), width=2)

    def _paint_blast_door(self, d, pts):
        p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
        # Heavy recessed blast-proof steel armored bunker door
        dq = [
            bilerp_quad(p3, p2, p1, p0, 0.30, 0.26),
            bilerp_quad(p3, p2, p1, p0, 0.70, 0.26),
            bilerp_quad(p3, p2, p1, p0, 0.70, 0.98),
            bilerp_quad(p3, p2, p1, p0, 0.30, 0.98),
        ]
        d.polygon(dq, fill=(48, 56, 62, 255), outline=(18, 20, 22, 255))
        # Center vertical door split + locking wheel
        m0 = bilerp_quad(p3, p2, p1, p0, 0.50, 0.28)
        m1 = bilerp_quad(p3, p2, p1, p0, 0.50, 0.96)
        d.line([m0, m1], fill=(22, 25, 28, 255), width=3)
        wheel = bilerp_quad(p3, p2, p1, p0, 0.60, 0.60)
        d.ellipse([wheel[0] - 5, wheel[1] - 5, wheel[0] + 5, wheel[1] + 5], fill=(232, 178, 42, 255), outline=(22, 22, 22, 255), width=2)
        # Hazard chevron header bar above blast door
        hq = [
            bilerp_quad(p3, p2, p1, p0, 0.26, 0.16),
            bilerp_quad(p3, p2, p1, p0, 0.74, 0.16),
            bilerp_quad(p3, p2, p1, p0, 0.74, 0.25),
            bilerp_quad(p3, p2, p1, p0, 0.26, 0.25),
        ]
        d.polygon(hq, fill=(228, 86, 12, 255), outline=(22, 22, 22, 255))

    def _paint_concrete_seams(self, d, pts, base_rgb, seed):
        p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
        for u in [0.28, 0.72]:
            a = bilerp_quad(p3, p2, p1, p0, u, 0.05)
            b = bilerp_quad(p3, p2, p1, p0, u, 0.95)
            d.line([a, b], fill=(44, 45, 46, 180), width=2)

    def _paint_armor_rivets(self, d, pts, base_rgb):
        p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
        hi = (min(255, base_rgb[0] + 55), min(255, base_rgb[1] + 52), min(255, base_rgb[2] + 45), 255)
        for u, v in [(0.12, 0.14), (0.88, 0.14), (0.12, 0.86), (0.88, 0.86)]:
            c = bilerp_quad(p0, p1, p2, p3, u, v)
            d.ellipse([c[0] - 2.5, c[1] - 2.5, c[0] + 2.5, c[1] + 2.5], fill=(20, 22, 24, 255))
            d.ellipse([c[0] - 1.4, c[1] - 1.4, c[0] + 1.4, c[1] + 1.4], fill=hi)


def save_multiscale(base_dir, name, base_w, base_h, hi_img):
    for suffix, sc in [("", 1), ("@2x", 2), ("@3x", 3)]:
        out = hi_img.resize((base_w * sc, base_h * sc), Image.Resampling.LANCZOS)
        out.save(os.path.join(base_dir, f"{name}{suffix}.png"), "PNG")


# ============================================================
# 1. NEW GLOWING BLUE-GOLD WEAPON POWER CORE CRATE
# ============================================================

def build_weapon_power_crate():
    mb = PainterlyMeshBuilder(yaw=math.radians(-45))
    # Heavy armored gunmetal case base with golden corner latches
    mb.add_box(-0.42, 0.42, -0.42, 0.42, 0.0, 0.20, STEEL_DARK, top_color=STEEL, style="metal", seed=501)
    # Glowing blue plasma core housing chamber
    mb.add_box(-0.34, 0.34, -0.34, 0.34, 0.20, 0.50, PLASMA_BLUE, top_color=PLASMA_CORE, style="plain", emissive=True, cast_shadow=False)
    # Golden reinforcing frame ribs wrapping the energy core
    for s in (-0.39, 0.27):
        mb.add_box(s, s + 0.12, -0.39, -0.27, 0.04, 0.58, GOLD, top_color=(255, 232, 128), style="metal", cast_shadow=False)
        mb.add_box(s, s + 0.12, 0.27, 0.39, 0.04, 0.58, GOLD, top_color=(255, 232, 128), style="metal", cast_shadow=False)
    # Armored top lid frame with central glowing core window
    mb.add_box(-0.40, 0.40, -0.40, 0.40, 0.50, 0.62, STEEL_DARK, top_color=GOLD, style="metal", cast_shadow=False, seed=505)
    mb.add_box(-0.22, 0.22, -0.22, 0.22, 0.62, 0.70, PLASMA_BLUE, top_color=PLASMA_CORE, emissive=True, cast_shadow=False)
    return mb


# ============================================================
# 2. HIGH-DETAIL 2.5D WAR-TORN MASONRY RUINS (210x210!)
#    Concrete plinth + arched windows + exposed rusty rebar + brick rubble
# ============================================================

def build_detailed_brick_ruin(damage_level):
    mb = PainterlyMeshBuilder(yaw=math.radians(-45))
    # Heavy stepped reinforced concrete foundation slab
    mb.add_box(-0.68, 0.68, -0.68, 0.68, 0.0, 0.14, CONCRETE_DARK, top_color=CONCRETE, style="concrete", seed=101)
    mb.add_box(-0.62, 0.62, -0.62, 0.62, 0.14, 0.20, (118, 114, 104), top_color=(134, 130, 120), style="concrete", cast_shadow=False, seed=102)

    if damage_level == 0:
        # Large L/U-shaped bombed-out urban building with shattered window walls
        # Back-left tall sunlit wall with twin arched/lintel windows
        mb.add_box(-0.58, 0.58, 0.24, 0.58, 0.20, 1.06, BRICK_LIT, top_color=CONCRETE, style="brick_window", seed=110)
        # Back-right perpendicular shaded wall with windows
        mb.add_box(-0.58, -0.24, -0.56, 0.28, 0.20, 1.02, BRICK_MID, top_color=CONCRETE, style="brick_window", seed=111)
        # Jagged blown-out second-story corner masonry piers
        mb.add_box(-0.58, 0.04, 0.26, 0.58, 1.06, 1.38, BRICK_LIT, top_color=(188, 108, 72), style="brick", seed=112)
        mb.add_box(-0.58, -0.24, -0.14, 0.28, 1.02, 1.32, BRICK_DARK, top_color=CONCRETE_DARK, style="brick", seed=113)
        mb.add_box(0.28, 0.58, 0.26, 0.58, 1.06, 1.24, BRICK_MID, top_color=CONCRETE, style="brick", seed=114)
        # Low front shattered courtyard sill wall (U-shape enclosure)
        mb.add_box(0.24, 0.58, -0.54, 0.26, 0.20, 0.52, BRICK_DARK, top_color=CONCRETE_DARK, style="brick", seed=115)
        # Interior charred timber floor joists & fallen roof beam
        mb.add_box(-0.24, 0.24, -0.38, 0.22, 0.20, 0.34, WOOD, top_color=(138, 102, 68), style="concrete", cast_shadow=False, seed=116)
        mb.add_sloped_box(-0.20, 0.16, -0.16, 0.26, 0.32, 0.38, 0.68, WOOD, top_color=(142, 104, 70), style="plain", cast_shadow=False)
        # Exposed rusty steel rebar rods poking out of fractured concrete/brick tops!
        mb.add_rebar((-0.44, 0.42, 1.36), (-0.42, 0.46, 1.56), color=RUST, width=3)
        mb.add_rebar((-0.24, 0.42, 1.36), (-0.16, 0.44, 1.54), color=RUST, width=3)
        mb.add_rebar((0.02, 0.42, 1.24), (0.14, 0.40, 1.38), color=RUST, width=3)
        mb.add_rebar((-0.42, -0.04, 1.30), (-0.46, -0.16, 1.48), color=RUST, width=3)
        mb.add_rebar((0.40, -0.22, 0.52), (0.46, -0.34, 0.68), color=RUST, width=2)
    elif damage_level == 1:
        mb.add_box(-0.58, 0.48, 0.24, 0.58, 0.20, 0.72, BRICK_MID, top_color=CONCRETE_DARK, style="brick_window", seed=120)
        mb.add_box(-0.58, -0.24, -0.48, 0.28, 0.20, 0.64, BRICK_DARK, top_color=CONCRETE_DARK, style="brick", seed=121)
        mb.add_box(-0.52, -0.02, 0.26, 0.56, 0.72, 0.90, BRICK_LIT, top_color=BRICK_DARK, style="brick", seed=122)
        mb.add_box(-0.24, 0.34, -0.36, 0.24, 0.20, 0.36, (88, 54, 40), top_color=WOOD, style="concrete", cast_shadow=False)
        mb.add_rebar((-0.38, 0.40, 0.88), (-0.30, 0.44, 1.08), color=RUST, width=3)
        mb.add_rebar((-0.40, -0.12, 0.64), (-0.46, -0.26, 0.82), color=RUST, width=3)
    else:
        mb.add_box(-0.54, 0.40, 0.20, 0.52, 0.20, 0.42, BRICK_DARK, top_color=BRICK_MID, style="brick", seed=130)
        mb.add_box(-0.52, -0.20, -0.40, 0.24, 0.20, 0.36, BRICK_DARK, top_color=CONCRETE_DARK, style="brick", seed=131)
        mb.add_box(-0.26, 0.34, -0.28, 0.24, 0.20, 0.30, (70, 56, 48), style="concrete", cast_shadow=False)
        mb.add_rebar((-0.32, 0.36, 0.42), (-0.22, 0.42, 0.60), color=RUST, width=3)
    return mb


# ============================================================
# 3. REALISTIC MILITARY CANVAS SANDBAG FORTIFICATION
#    Khaki/olive sacks + stitched seams + tied knots + wooden stakes + barbed wire!
# ============================================================

def render_realistic_sandbag(w, h):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # Ground shadow under curved parapet
    sh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([w * 0.10, h * 0.48, w * 0.94, h * 0.88], fill=(10, 12, 10, 118))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(radius=w * 0.028)))

    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    def draw_canvas_sack(cx, cy, sw, sh_h, angle_deg, base_col):
        pad = 14
        bw, bh = int(sw + pad * 2), int(sh_h + pad * 2)
        sack = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
        sd = ImageDraw.Draw(sack)
        dark = (max(0, base_col[0] - 36), max(0, base_col[1] - 32), max(0, base_col[2] - 24), 255)
        lit = (min(255, base_col[0] + 24), min(255, base_col[1] + 22), min(255, base_col[2] + 16), 255)
        seam = (max(0, base_col[0] - 58), max(0, base_col[1] - 52), max(0, base_col[2] - 42), 235)

        # Lower shaded burlap side wall
        sd.rounded_rectangle([pad, pad + 6, bw - pad, bh - pad + 4], radius=int(sh_h * 0.36), fill=dark, outline=(22, 20, 16, 255), width=3)
        # Main taut rectangular-cushion canvas top
        sd.rounded_rectangle([pad, pad, bw - pad, bh - pad - 4], radius=int(sh_h * 0.34), fill=base_col + (255,), outline=(24, 22, 18, 255), width=3)
        # Top sunlit fabric highlight fold
        sd.rounded_rectangle([pad + 6, pad + 4, bw - pad - 6, pad + int(sh_h * 0.44)], radius=int(sh_h * 0.22), fill=lit)
        # Stitched center seam dashes
        y_mid = pad + int(sh_h * 0.48)
        for sx in range(pad + 14, bw - pad - 14, 12):
            sd.line([(sx, y_mid), (sx + 6, y_mid)], fill=seam, width=2)
        # Tied cloth rope choke-knots at both ends!
        for ex in (pad + 9, bw - pad - 9):
            sd.line([(ex, pad + 5), (ex, bh - pad - 5)], fill=(36, 30, 22, 245), width=4)
            sd.line([(ex - 3, pad + 10), (ex + 3, pad + 10)], fill=(196, 178, 134, 220), width=2)
        rot = sack.rotate(angle_deg, resample=Image.Resampling.BICUBIC, expand=True)
        layer.alpha_composite(rot, (int(cx - rot.width * 0.5), int(cy - rot.height * 0.5)))

    # Driven timber stakes backing the sandbag trench wall
    for sx, sy in [(w * 0.22, h * 0.40), (w * 0.46, h * 0.30), (w * 0.72, h * 0.38)]:
        d.rectangle([sx - 7, sy - 26, sx + 7, sy + 24], fill=WOOD + (255,), outline=(22, 18, 14, 255), width=3)
        d.ellipse([sx - 7, sy - 30, sx + 7, sy - 22], fill=(148, 112, 76, 255), outline=(22, 18, 14, 255), width=2)

    # 3 staggered courses of curved military khaki & olive-drab sandbags (back-to-front painter's order)
    sacks = [
        # Tier 1 (Bottom row)
        (0.24, 0.54, 0.24, 0.11,  28, KHAKI_DARK),
        (0.45, 0.44, 0.25, 0.11,  24, OLIVE_DARK),
        (0.67, 0.46, 0.24, 0.11, -24, KHAKI_DARK),
        (0.81, 0.58, 0.23, 0.11, -30, (92, 86, 60)),
        # Tier 2 (Middle overlapping row)
        (0.22, 0.47, 0.24, 0.11,  28, OLIVE),
        (0.42, 0.38, 0.25, 0.11,  22, KHAKI),
        (0.63, 0.40, 0.25, 0.11, -22, (112, 108, 76)),
        (0.77, 0.51, 0.24, 0.11, -28, KHAKI),
        # Tier 3 (Top sunlit crown sacks)
        (0.32, 0.37, 0.24, 0.105, 25, (154, 142, 106)),
        (0.54, 0.34, 0.25, 0.105,  2, (124, 126, 86)),
        (0.71, 0.43, 0.24, 0.105, -26, (152, 140, 104)),
        # Front bracing lower sacks
        (0.36, 0.64, 0.24, 0.11,  22, KHAKI),
        (0.58, 0.66, 0.25, 0.11, -18, OLIVE),
    ]
    for cx, cy, sw, sh_h, ang, col in sacks:
        draw_canvas_sack(w * cx, h * cy, w * sw, h * sh_h, ang, col)

    # Front timber stakes + coiled steel barbed wire entanglement!
    stakes = [(w * 0.18, h * 0.68), (w * 0.48, h * 0.78), (w * 0.80, h * 0.70)]
    for sx, sy in stakes:
        d.rectangle([sx - 5, sy - 22, sx + 5, sy + 14], fill=(98, 68, 44, 255), outline=(22, 18, 14, 255), width=2)
    # Coiled barbed wire loops strung across the front stakes
    for i in range(6):
        t = i / 5.0
        wx = w * (0.20 + t * 0.58)
        wy = h * (0.64 + math.sin(t * math.pi) * 0.12)
        d.arc([wx - 22, wy - 16, wx + 22, wy + 16], start=0, end=360, fill=(58, 64, 68, 240), width=3)
        d.arc([wx - 20, wy - 15, wx + 20, wy + 15], start=200, end=340, fill=(168, 178, 184, 235), width=2)
        # Sharp wire barbs
        d.line([(wx - 6, wy - 16), (wx + 6, wy - 12)], fill=(210, 218, 224, 240), width=2)
        d.line([(wx + 6, wy + 12), (wx - 4, wy + 16)], fill=(42, 46, 50, 240), width=2)

    layer = apply_variable_ink_outline(layer, thickness=max(3, w // 125))
    img.alpha_composite(layer)
    return img


# ============================================================
# 4. UPGRADED COMMAND HQ FORTRESS (216x216)
#    Tiered concrete plinth + blast steel door + sandbag apron + eagle crest + war flag + radar pedestal
# ============================================================

def build_detailed_hq_bunker(destroyed=False):
    mb = PainterlyMeshBuilder(yaw=math.radians(-45))
    # Two-tier heavy reinforced concrete stepped foundation base
    mb.add_box(-0.72, 0.72, -0.72, 0.72, 0.0, 0.14, CONCRETE_DARK, top_color=CONCRETE, style="concrete", seed=300)
    mb.add_box(-0.62, 0.62, -0.62, 0.62, 0.14, 0.24, (118, 114, 106), top_color=CONCRETE, style="concrete", cast_shadow=False, seed=301)

    if destroyed:
        mb.add_box(-0.50, 0.50, -0.50, 0.50, 0.24, 0.50, (54, 42, 36), top_color=(36, 30, 28), style="concrete", seed=302)
        mb.add_box(-0.24, 0.24, -0.24, 0.24, 0.50, 0.62, ORANGE, top_color=ORANGE_GLOW, emissive=True)
        mb.add_rebar((-0.34, 0.22, 0.50), (-0.28, 0.30, 0.74), color=RUST, width=3)
        mb.add_rebar((0.24, -0.28, 0.50), (0.34, -0.34, 0.70), color=RUST, width=3)
    else:
        # Protective sandbag breastwork ring along front concrete apron
        mb.add_box(-0.56, 0.56, 0.54, 0.68, 0.14, 0.34, KHAKI_DARK, top_color=KHAKI, style="concrete", cast_shadow=False, seed=303)
        mb.add_box(0.54, 0.68, -0.56, 0.56, 0.14, 0.34, KHAKI_DARK, top_color=KHAKI, style="concrete", cast_shadow=False, seed=304)

        # Heavy bunker main blockhouse with blast-proof armored steel doorway on front-left wall!
        mb.add_box(-0.52, 0.52, -0.52, 0.52, 0.24, 0.78, CONCRETE_DARK, top_color=CONCRETE, front_color=CONCRETE_DARK, style="blast_door", seed=305)
        # Corner bolted steel reinforcement columns
        for sx in (-0.54, 0.38):
            for sy in (-0.54, 0.38):
                mb.add_box(sx, sx + 0.16, sy, sy + 0.16, 0.24, 0.82, STEEL_DARK, top_color=STEEL_BRIGHT, style="metal", cast_shadow=False)
        # Armored rooftop command deck & Golden Eagle Command Crest
        mb.add_box(-0.44, 0.44, -0.44, 0.44, 0.78, 0.86, OLIVE_DARK, top_color=OLIVE, style="metal", cast_shadow=False, seed=308)
        mb.add_box(-0.32, 0.32, -0.22, 0.22, 0.86, 0.93, GOLD, top_color=(255, 230, 118), style="metal", cast_shadow=False)
        mb.add_box(-0.14, 0.14, -0.36, 0.36, 0.86, 0.95, GOLD, top_color=(255, 240, 148), style="metal", cast_shadow=False)
        # Radar tower pedestal
        mb.add_box(-0.40, -0.22, -0.40, -0.22, 0.86, 1.24, STEEL_DARK, top_color=STEEL_BRIGHT, style="metal", cast_shadow=False)
        # Tactical military war flag
        mb.add_box(0.28, 0.33, -0.38, -0.33, 0.86, 1.38, STEEL_BRIGHT, style="plain", cast_shadow=False)
        mb.add_box(0.32, 0.62, -0.38, -0.33, 1.12, 1.34, ORANGE, top_color=ORANGE_GLOW, style="plain", cast_shadow=False)
    return mb


# ============================================================
# 5. EXECUTE BUILD #4 ASSET GENERATION
# ============================================================

print("Rendering Build #4 Weapon Power Core (`item_weapon_power`)...")
save_multiscale(
    VEHICLES_DIR, "item_weapon_power", 84, 84,
    build_weapon_power_crate().render(384, 384, scale=205, center_y_ratio=0.62, outer_ink=4)
)

print("Rendering Build #4 High-Detail Architectural Ruins (210x210), Canvas Sandbags & Command HQ Fortress (216x216)...")
save_multiscale(
    TILES_DIR, "prop_brick_ruin_full", 210, 210,
    build_detailed_brick_ruin(0).render(640, 640, scale=218, center_y_ratio=0.66, outer_ink=4, ground_rubble=True)
)
save_multiscale(
    TILES_DIR, "prop_brick_ruin_damaged", 210, 210,
    build_detailed_brick_ruin(1).render(640, 640, scale=218, center_y_ratio=0.66, outer_ink=4, ground_rubble=True)
)
save_multiscale(
    TILES_DIR, "prop_brick_ruin_critical", 210, 210,
    build_detailed_brick_ruin(2).render(640, 640, scale=218, center_y_ratio=0.66, outer_ink=4, ground_rubble=True)
)
save_multiscale(
    TILES_DIR, "prop_sandbag", 142, 142,
    render_realistic_sandbag(480, 480)
)
save_multiscale(
    TILES_DIR, "prop_hq_bunker", 216, 216,
    build_detailed_hq_bunker(False).render(680, 680, scale=228, center_y_ratio=0.66, outer_ink=5)
)
save_multiscale(
    TILES_DIR, "prop_hq_destroyed", 216, 216,
    build_detailed_hq_bunker(True).render(680, 680, scale=228, center_y_ratio=0.66, outer_ink=5, ground_rubble=True)
)

print("Build #4 high-detail architecture, sandbags, HQ & weapon power core generated!")
