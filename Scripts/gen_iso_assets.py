#!/usr/bin/env python3
"""
True 2.5D Painterly Heavy-Impasto Realistic Military Tactical Isometric Renderer (Build #3).
- True 35.264° orthographic isometric projection (all 45° rotated structures align strictly to ±30° iso axes!)
- Per-face directional gradients, procedural paint-brush / metal-grime / brick-course textures, battle scratches
- Bright sun-side rim highlights + variable-weight dark hand-inked outlines + dual-layer AO & cast shadows
- 1.6x enlarged vehicle & battlefield prop scales for rich, legible iPhone 16+ & iPad combat visuals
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

for d in (VEHICLES_DIR, TILES_DIR):
    os.makedirs(d, exist_ok=True)
    for fn in os.listdir(d):
        if fn.endswith(".png"):
            os.remove(os.path.join(d, fn))

# Military Heavy-Impasto Palette (RGB)
OLIVE = (76, 92, 62)
OLIVE_DARK = (48, 58, 40)
STEEL = (68, 78, 86)
STEEL_DARK = (32, 37, 42)
STEEL_BRIGHT = (138, 152, 162)
BRICK_LIT = (168, 84, 52)
BRICK_MID = (138, 66, 40)
BRICK_DARK = (92, 42, 26)
DESERT = (182, 154, 108)
DESERT_LIT = (212, 186, 138)
DESERT_DARK = (124, 100, 68)
ORANGE = (232, 84, 6)
ORANGE_GLOW = (255, 178, 44)
CRIMSON = (188, 38, 32)
CHARCOAL = (40, 43, 48)
MED_GREEN = (46, 182, 86)
GOLD = (238, 192, 58)
CONCRETE = (146, 142, 132)
CONCRETE_DARK = (98, 95, 88)
WOOD = (118, 84, 56)
RUST = (142, 64, 34)
WHITE = (244, 240, 230)
INK_DARK = (18, 19, 22, 255)

# TRUE Isometric Orthographic Projection:
# Pitch = arcsin(tan(30°)) = 35.2643897° -> every 45°-rotated axis projects at EXACTLY ±30.0° on screen!
CAM_PITCH = math.asin(math.tan(math.radians(30.0)))
COS_P = math.cos(CAM_PITCH)  # sqrt(2/3) ≈ 0.8165
SIN_P = math.sin(CAM_PITCH)  # sqrt(1/3) ≈ 0.5774

# Strong dramatic 45° top-left sunlight for clear lit-left vs shaded-right volumetric layering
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
    """Pre-generates a rich impasto brushstroke + metallic wear + micro-grit grayscale tile."""
    rng = random.Random(seed)
    img = Image.new("L", (size, size), 128)
    d = ImageDraw.Draw(img)
    # Broad mottled painterly blotches
    for _ in range(280):
        x = rng.randint(-16, size)
        y = rng.randint(-16, size)
        rw = rng.randint(8, 30)
        rh = rng.randint(4, 18)
        val = rng.randint(96, 162)
        d.ellipse([x, y, x + rw, y + rh], fill=val)
    img = img.filter(ImageFilter.GaussianBlur(radius=3.0))
    d = ImageDraw.Draw(img)
    # Fine metallic battle scratches & weathering flecks
    for _ in range(220):
        x = rng.randint(0, size - 1)
        y = rng.randint(0, size - 1)
        ang = rng.uniform(0, math.tau)
        ln = rng.uniform(4, 18)
        val = rng.choice([76, 86, 178, 192])
        d.line([(x, y), (x + math.cos(ang) * ln, y + math.sin(ang) * ln)], fill=val, width=1)
    for _ in range(900):
        x = rng.randint(0, size - 1)
        y = rng.randint(0, size - 1)
        d.point((x, y), fill=rng.randint(84, 174))
    return img


NOISE_TILE = make_painterly_noise_tile(256, seed=42)


def shade_rgb(base_rgb, normal, emissive=False):
    if emissive:
        return base_rgb
    ndotl = v_dot(normal, LIGHT_DIR)
    # Rich painterly warm-lit vs cool-shadow color shift!
    if ndotl > 0.0:
        f = 0.56 + 0.56 * ndotl
        r = int(min(255, base_rgb[0] * f + 10 * ndotl))
        g = int(min(255, base_rgb[1] * f + 6 * ndotl))
        b = int(min(255, base_rgb[2] * f - 4 * ndotl))
    else:
        f = max(0.32, 0.56 + 0.24 * ndotl)
        r = int(max(0, base_rgb[0] * f - 6))
        g = int(max(0, base_rgb[1] * f - 4))
        b = int(min(255, base_rgb[2] * f + 6))  # Cool blue-slate bounce in shadow
    return (max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))


def lerp_pt(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def bilerp_quad(p0, p1, p2, p3, u, v):
    top = lerp_pt(p0, p1, u)
    bot = lerp_pt(p3, p2, u)
    return lerp_pt(top, bot, v)


def apply_variable_ink_outline(img, thickness=3):
    """Adds a bold comic/tactical variable-weight dark ink outer silhouette (heavier on bottom-right shadow side)."""
    alpha = img.split()[3]
    # Base silhouette expansion
    base_dil = alpha.filter(ImageFilter.MaxFilter(size=thickness * 2 + 1))
    # Shadow-side extra weight offset (+2px right, +2px down)
    shifted = ImageChops.offset(base_dil, max(1, thickness // 2), max(1, thickness // 2))
    combined_mask = ImageChops.lighter(base_dil, shifted)
    # Soften outermost 1px edge slightly for anti-aliased ink
    combined_mask = combined_mask.filter(ImageFilter.GaussianBlur(radius=0.6))

    outline_layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ink_solid = Image.new("RGBA", img.size, INK_DARK)
    outline_layer.paste(ink_solid, (0, 0), mask=combined_mask)
    outline_layer.alpha_composite(img)
    return outline_layer


class PainterlyMeshBuilder:
    """
    3D Isometric Mesh Builder with painterly per-face shading:
    - Vertical ambient-occlusion gradient + directional sun highlight
    - Procedural paint/grit/wear texture modulation
    - Optional 3D-projected staggered brick courses, rivets, track wheels, or camo patches
    - Crisp sun-facing rim highlight + hand-inked inner seams + bold outer silhouette ink
    """

    def __init__(self, yaw=0.0):
        self.yaw = yaw
        self.faces = []  # (world_pts, normal, base_rgb, style, emissive, seed)
        self.shadow_polys = []
        self.ao_polys = []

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
            # Ground AO footprint
            if z0 < 0.14:
                self.ao_polys.append([(p[0], p[1], 0.0) for p in w[0:4]])
            # Long 45° directional sun cast shadow toward bottom-right (+X, -Y)
            self.shadow_polys.append([(p[0] + p[2] * 0.56, p[1] - p[2] * 0.34, 0.0) for p in w[4:8]])

        # Note quad ordering: [bottom-left, bottom-right, top-right, top-left] for vertical walls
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

    def add_cylinder_y(self, cx, y0, y1, cz, radius, color, sides=8):
        ring0, ring1 = [], []
        for i in range(sides):
            ang = math.tau * i / sides
            px = cx + math.cos(ang) * radius
            pz = cz + math.sin(ang) * radius
            ring0.append(rot_z((px, y0, pz), self.yaw))
            ring1.append(rot_z((px, y1, pz), self.yaw))
        for i in range(sides):
            j = (i + 1) % sides
            pts = [ring0[i], ring0[j], ring1[j], ring1[i]]
            n = v_norm(v_cross(v_sub(pts[1], pts[0]), v_sub(pts[2], pts[0])))
            if v_dot(n, (0.0, -COS_P, SIN_P)) <= -0.04:
                continue
            self.faces.append((pts, n, color, "barrel", False, i * 11))
        cap = list(reversed(ring1))
        n = v_norm(v_cross(v_sub(cap[1], cap[0]), v_sub(cap[2], cap[0])))
        if v_dot(n, (0.0, -COS_P, SIN_P)) > -0.04:
            self.faces.append((cap, n, (20, 22, 24), "plain", False, 99))

    def render(self, width, height, scale, center_y_ratio=0.59, draw_shadows=True, outer_ink=3):
        cx = width * 0.5
        cy = height * center_y_ratio

        # 1. Ground shadow canvas (separate so outer ink outline doesn't wrap the shadow!)
        shadow_canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        if draw_shadows:
            if self.shadow_polys:
                cast_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
                cd = ImageDraw.Draw(cast_layer)
                for poly in self.shadow_polys:
                    cd.polygon([project(p, cx, cy, scale)[0] for p in poly], fill=(10, 12, 14, 92))
                cast_layer = cast_layer.filter(ImageFilter.GaussianBlur(radius=max(3, width * 0.022)))
                shadow_canvas.alpha_composite(cast_layer)
            if self.ao_polys:
                ao_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
                ad = ImageDraw.Draw(ao_layer)
                for poly in self.ao_polys:
                    ad.polygon([project(p, cx, cy, scale)[0] for p in poly], fill=(0, 0, 0, 118))
                ao_layer = ao_layer.filter(ImageFilter.GaussianBlur(radius=max(2, width * 0.012)))
                shadow_canvas.alpha_composite(ao_layer)

        # 2. Painterly shaded 3D object canvas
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

        # 3. Bold variable-weight hand-inked outer silhouette contour
        if outer_ink > 0:
            obj_canvas = apply_variable_ink_outline(obj_canvas, thickness=outer_ink)

        # 4. Composite object over soft ground shadow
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

        # Mask for polygon face
        mask = Image.new("L", (bw, bh), 0)
        ImageDraw.Draw(mask).polygon(local_pts, fill=255)

        # Base vertical/diagonal gradient patch (gives rounded volumetric impasto feel!)
        patch = Image.new("RGBA", (bw, bh), lit_rgb + (255,))
        pd = ImageDraw.Draw(patch)
        if not emissive and bh > 4:
            # Top-to-bottom subtle tonal gradient (brighter at top, deeper AO toward bottom)
            steps = min(14, max(4, bh // 4))
            for s in range(steps):
                t = s / max(1, steps - 1)
                sy0 = int(bh * s / steps)
                sy1 = int(bh * (s + 1) / steps) + 1
                mod = 1.11 - 0.24 * t  # Brighter top, richer dark base
                c = (
                    max(0, min(255, int(lit_rgb[0] * mod))),
                    max(0, min(255, int(lit_rgb[1] * mod))),
                    max(0, min(255, int(lit_rgb[2] * mod))),
                    255,
                )
                pd.rectangle([0, sy0, bw, sy1], fill=c)

            # Composite painterly noise & battle-wear grain onto face
            ox = (seed * 37) % (NOISE_TILE.width - min(bw, NOISE_TILE.width - 1))
            oy = (seed * 53) % (NOISE_TILE.height - min(bh, NOISE_TILE.height - 1))
            crop_n = NOISE_TILE.crop((ox, oy, ox + min(bw, NOISE_TILE.width - ox), oy + min(bh, NOISE_TILE.height - oy)))
            if crop_n.size != (bw, bh):
                crop_n = crop_n.resize((bw, bh), Image.Resampling.BILINEAR)
            # Blend grayscale texture softly over RGB channels
            n_rgb = Image.merge("RGBA", (crop_n, crop_n, crop_n, Image.new("L", (bw, bh), 255)))
            mult = ImageChops.multiply(patch, n_rgb)
            # Mix 32% texture strength (stronger on brick/concrete/sandbag)
            tex_strength = 0.44 if ("brick" in style or "concrete" in style or "sandbag" in style) else 0.30
            patch = Image.blend(patch, mult, tex_strength)
            pd = ImageDraw.Draw(patch)

            # Style-specific hand-painted tactical detail!
            if style == "brick" and len(local_pts) == 4:
                self._paint_brick_courses(pd, local_pts, lit_rgb, seed)
            elif style == "track" and len(local_pts) == 4:
                self._paint_track_wheels(pd, local_pts, seed)
            elif style == "top_metal" and len(local_pts) == 4 and bw > 20 and bh > 16:
                self._paint_armor_rivets_and_scratches(pd, local_pts, lit_rgb, seed)
            elif style == "sandbag" and len(local_pts) == 4:
                self._paint_sandbag_seams(pd, local_pts, lit_rgb)
            elif style == "concrete" and len(local_pts) == 4:
                self._paint_concrete_seams(pd, local_pts, lit_rgb, seed)

        # Paste clipped face onto object canvas
        canvas.paste(patch, (x0, y0), mask=mask)

        # Crisp hand-inked interior panel lines + bright sun-facing metallic/masonry edge highlight
        cd = ImageDraw.Draw(canvas)
        if style != "barrel":
            cd.line(pts + [pts[0]], fill=(22, 24, 28, 210), width=ink_w)
            # Bright specular rim highlight on top-most sun edge
            if not emissive and len(pts) >= 4:
                rim_col = (
                    min(255, int(lit_rgb[0] * 1.38 + 26)),
                    min(255, int(lit_rgb[1] * 1.38 + 24)),
                    min(255, int(lit_rgb[2] * 1.35 + 18)),
                    215,
                )
                if style.startswith("top_"):
                    cd.line([pts[0], pts[3], pts[2]], fill=rim_col, width=max(1, ink_w))
                else:
                    # Top lip of vertical wall (pts[2] -> pts[3])
                    cd.line([pts[2], pts[3]], fill=rim_col, width=max(1, ink_w))

    def _paint_brick_courses(self, d, pts, base_rgb, seed):
        # pts: [bot0, bot1, top1, top0]
        p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
        mortar = (38, 30, 26, 200)
        rng = random.Random(seed)
        rows = 6
        cols = 4
        # Individual varied bricks
        for r in range(rows):
            v0 = r / rows
            v1 = (r + 1) / rows
            offset = 0.5 / cols if (r % 2 == 1) else 0.0
            for c in range(-1, cols + 1):
                u0 = max(0.0, min(1.0, c / cols + offset))
                u1 = max(0.0, min(1.0, (c + 1) / cols + offset))
                if u1 - u0 < 0.03:
                    continue
                delta = rng.randint(-22, 20)
                bc = (
                    max(0, min(255, base_rgb[0] + delta)),
                    max(0, min(255, base_rgb[1] + delta // 2)),
                    max(0, min(255, base_rgb[2] + delta // 2)),
                    255,
                )
                q = [
                    bilerp_quad(p3, p2, p1, p0, u0, v0),
                    bilerp_quad(p3, p2, p1, p0, u1, v0),
                    bilerp_quad(p3, p2, p1, p0, u1, v1),
                    bilerp_quad(p3, p2, p1, p0, u0, v1),
                ]
                d.polygon(q, fill=bc, outline=mortar)

    def _paint_track_wheels(self, d, pts, seed):
        p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
        # Draw 4 recessed bogie road wheels & vertical tread cleats along track side
        for i in range(4):
            u = 0.16 + i * 0.22
            c = bilerp_quad(p3, p2, p1, p0, u, 0.56)
            r = max(3, int(math.hypot(p1[0] - p0[0], p1[1] - p0[1]) * 0.09))
            d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=(22, 24, 26, 240), outline=(88, 96, 102, 220), width=2)
            d.ellipse([c[0] - r * 0.45, c[1] - r * 0.45, c[0] + r * 0.45, c[1] + r * 0.45], fill=(112, 100, 76, 220))
        for i in range(1, 9):
            u = i / 9.0
            a = bilerp_quad(p3, p2, p1, p0, u, 0.05)
            b = bilerp_quad(p3, p2, p1, p0, u, 0.95)
            d.line([a, b], fill=(16, 18, 20, 150), width=2)

    def _paint_armor_rivets_and_scratches(self, d, pts, base_rgb, seed):
        p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
        hi = (min(255, base_rgb[0] + 55), min(255, base_rgb[1] + 52), min(255, base_rgb[2] + 45), 220)
        # Corner bolted rivets
        for u, v in [(0.12, 0.14), (0.88, 0.14), (0.12, 0.86), (0.88, 0.86)]:
            c = bilerp_quad(p0, p1, p2, p3, u, v)
            d.ellipse([c[0] - 2.5, c[1] - 2.5, c[0] + 2.5, c[1] + 2.5], fill=(22, 24, 26, 220))
            d.ellipse([c[0] - 1.5, c[1] - 1.5, c[0] + 1.5, c[1] + 1.5], fill=hi)
        # Fine metallic edge wear scratches
        rng = random.Random(seed)
        for _ in range(3):
            u0, v0 = rng.uniform(0.15, 0.85), rng.uniform(0.15, 0.85)
            a = bilerp_quad(p0, p1, p2, p3, u0, v0)
            b = bilerp_quad(p0, p1, p2, p3, min(0.95, u0 + rng.uniform(-0.18, 0.18)), min(0.95, v0 + rng.uniform(-0.18, 0.18)))
            d.line([a, b], fill=hi, width=1)

    def _paint_sandbag_seams(self, d, pts, base_rgb):
        p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
        seam = (64, 52, 34, 175)
        for v in [0.35, 0.68]:
            a = bilerp_quad(p3, p2, p1, p0, 0.05, v)
            b = bilerp_quad(p3, p2, p1, p0, 0.95, v)
            d.line([a, b], fill=seam, width=2)

    def _paint_concrete_seams(self, d, pts, base_rgb, seed):
        p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
        for u in [0.33, 0.66]:
            a = bilerp_quad(p3, p2, p1, p0, u, 0.05)
            b = bilerp_quad(p3, p2, p1, p0, u, 0.95)
            d.line([a, b], fill=(42, 44, 46, 140), width=2)


def save_multiscale(base_dir, name, base_w, base_h, hi_img):
    for suffix, sc in [("", 1), ("@2x", 2), ("@3x", 3)]:
        out = hi_img.resize((base_w * sc, base_h * sc), Image.Resampling.LANCZOS)
        out.save(os.path.join(base_dir, f"{name}{suffix}.png"), "PNG")


# ============================================================
# 1. HEAVY-IMPASTO 16-DIRECTION ISOMETRIC VEHICLES (1.6x SCALE!)
# ============================================================

def build_player_hull(yaw):
    mb = PainterlyMeshBuilder(yaw)
    # Left & Right Heavy Treads with recessed road wheels
    for sx in (-0.43, 0.43):
        mb.add_box(sx - 0.14, sx + 0.14, -0.60, 0.58, 0.0, 0.26, STEEL_DARK, top_color=STEEL, style="track", seed=10)
        # Weathered desert-tan armored side skirts with reactive armor panels
        mb.add_box(sx - 0.155, sx + 0.155, -0.56, 0.54, 0.20, 0.34, DESERT_DARK, top_color=DESERT, style="metal", seed=20)
    # Core armored hull
    mb.add_box(-0.33, 0.33, -0.56, 0.54, 0.09, 0.37, DESERT_DARK, top_color=DESERT, style="metal", seed=30)
    # Front sloped assault glacis
    mb.add_sloped_box(-0.31, 0.31, 0.18, 0.60, 0.13, 0.39, 0.24, DESERT, top_color=DESERT_LIT, style="metal", seed=40)
    # Tactical high-vis orange assault chevron stripe
    mb.add_box(-0.23, 0.23, 0.36, 0.47, 0.29, 0.35, ORANGE, top_color=ORANGE_GLOW, style="plain", cast_shadow=False)
    # Armored headlights
    mb.add_box(-0.28, -0.18, 0.52, 0.59, 0.23, 0.30, ORANGE_GLOW, emissive=True, cast_shadow=False)
    mb.add_box(0.18, 0.28, 0.52, 0.59, 0.23, 0.30, ORANGE_GLOW, emissive=True, cast_shadow=False)
    # Rear engine deck, exhaust radiator & spare fuel drums
    mb.add_box(-0.27, 0.27, -0.54, -0.22, 0.36, 0.43, STEEL_DARK, top_color=STEEL, style="metal", seed=50)
    mb.add_box(-0.22, 0.22, -0.48, -0.28, 0.43, 0.46, (30, 34, 38), style="plain", cast_shadow=False)
    return mb


def build_player_turret(yaw):
    mb = PainterlyMeshBuilder(yaw)
    # Sculpted Option 02 Light Assault Turret
    mb.add_box(-0.28, 0.28, -0.30, 0.28, 0.39, 0.64, DESERT, top_color=DESERT_LIT, style="metal", cast_shadow=False, seed=60)
    # Turret cheek reactive armor plates
    mb.add_box(-0.31, 0.31, -0.12, 0.22, 0.44, 0.60, DESERT_DARK, top_color=DESERT, style="metal", cast_shadow=False, seed=65)
    # Rear stowage rack
    mb.add_box(-0.24, 0.24, -0.42, -0.26, 0.44, 0.61, STEEL_DARK, top_color=STEEL, style="metal", cast_shadow=False, seed=70)
    # Heavy armored dual-gun mantlet
    mb.add_box(-0.22, 0.22, 0.24, 0.39, 0.44, 0.62, STEEL_DARK, top_color=STEEL_BRIGHT, style="metal", cast_shadow=False, seed=75)
    # Prominent Twin 30mm Rapid Autocannons with cooling jackets & muzzle brakes
    for bx in (-0.11, 0.11):
        mb.add_cylinder_y(bx, 0.34, 0.98, 0.53, 0.048, STEEL_BRIGHT)
        mb.add_box(bx - 0.06, bx + 0.06, 0.42, 0.62, 0.47, 0.59, STEEL_DARK, top_color=STEEL, style="plain", cast_shadow=False)
        mb.add_box(bx - 0.065, bx + 0.065, 0.90, 1.02, 0.465, 0.595, STEEL_DARK, top_color=STEEL_BRIGHT, style="plain", cast_shadow=False)
    # Commander cupola + tactical orange target-acquisition beacon
    mb.add_box(-0.12, 0.12, -0.16, 0.08, 0.64, 0.74, STEEL_DARK, top_color=DESERT_LIT, style="metal", cast_shadow=False, seed=80)
    mb.add_box(0.14, 0.22, -0.24, -0.16, 0.64, 0.72, ORANGE, top_color=ORANGE_GLOW, emissive=True, cast_shadow=False)
    return mb


def build_enemy_scout(yaw):
    mb = PainterlyMeshBuilder(yaw)
    for sx in (-0.37, 0.37):
        mb.add_box(sx - 0.12, sx + 0.12, -0.52, 0.50, 0.0, 0.24, STEEL_DARK, top_color=CHARCOAL, style="track", seed=11)
    # Red-and-Black Urban Camo Fast Recon Chassis
    mb.add_box(-0.29, 0.29, -0.48, 0.48, 0.08, 0.34, CHARCOAL, top_color=(58, 60, 68), style="metal", seed=21)
    mb.add_sloped_box(-0.27, 0.27, 0.16, 0.54, 0.11, 0.36, 0.22, CRIMSON, top_color=(212, 54, 42), style="metal", seed=31)
    mb.add_box(-0.24, 0.24, -0.45, -0.22, 0.33, 0.39, (152, 32, 28), style="metal", seed=41)
    # Angular hostile turret
    mb.add_box(-0.23, 0.23, -0.24, 0.24, 0.36, 0.58, CHARCOAL, top_color=(72, 74, 82), style="metal", cast_shadow=False, seed=51)
    mb.add_box(-0.15, 0.15, -0.12, 0.16, 0.58, 0.65, CRIMSON, top_color=(224, 62, 46), style="metal", cast_shadow=False)
    # Rapid cannon
    mb.add_cylinder_y(0.0, 0.22, 0.86, 0.48, 0.050, STEEL_BRIGHT)
    mb.add_box(-0.07, 0.07, 0.78, 0.90, 0.41, 0.55, CRIMSON, top_color=ORANGE_GLOW, style="plain", cast_shadow=False)
    return mb


def build_enemy_medium(yaw):
    mb = PainterlyMeshBuilder(yaw)
    for sx in (-0.45, 0.45):
        mb.add_box(sx - 0.15, sx + 0.15, -0.60, 0.60, 0.0, 0.28, STEEL_DARK, top_color=STEEL, style="track", seed=12)
    mb.add_box(-0.35, 0.35, -0.56, 0.56, 0.09, 0.40, OLIVE_DARK, top_color=OLIVE, style="metal", seed=22)
    mb.add_sloped_box(-0.33, 0.33, 0.22, 0.62, 0.13, 0.41, 0.25, OLIVE, top_color=(98, 118, 82), style="metal", seed=32)
    mb.add_box(-0.39, 0.39, -0.36, 0.36, 0.24, 0.35, STEEL_DARK, top_color=OLIVE_DARK, style="metal", seed=42)
    mb.add_box(-0.25, 0.25, 0.35, 0.46, 0.33, 0.38, CRIMSON, top_color=(214, 54, 44), style="plain", cast_shadow=False)
    mb.add_box(-0.30, 0.30, -0.32, 0.30, 0.40, 0.70, OLIVE_DARK, top_color=(96, 114, 80), style="metal", cast_shadow=False, seed=52)
    mb.add_box(-0.16, 0.16, -0.18, 0.10, 0.70, 0.79, STEEL_DARK, top_color=STEEL_BRIGHT, style="metal", cast_shadow=False)
    mb.add_cylinder_y(0.0, 0.28, 1.02, 0.56, 0.062, STEEL_BRIGHT)
    mb.add_box(-0.09, 0.09, 0.50, 0.70, 0.47, 0.65, OLIVE_DARK, top_color=OLIVE, style="plain", cast_shadow=False)
    mb.add_box(-0.09, 0.09, 0.92, 1.06, 0.47, 0.65, STEEL_DARK, top_color=STEEL_BRIGHT, style="plain", cast_shadow=False)
    return mb


def build_boss_iron_behemoth(yaw):
    mb = PainterlyMeshBuilder(yaw)
    for sx in (-0.65, 0.65):
        mb.add_box(sx - 0.19, sx + 0.19, -0.80, 0.80, 0.0, 0.36, STEEL_DARK, top_color=STEEL, style="track", seed=13)
    mb.add_box(-0.53, 0.53, -0.74, 0.74, 0.11, 0.50, STEEL_DARK, top_color=STEEL, style="metal", seed=23)
    mb.add_sloped_box(-0.50, 0.50, 0.36, 0.82, 0.15, 0.51, 0.29, STEEL, top_color=STEEL_BRIGHT, style="metal", seed=33)
    mb.add_box(-0.46, 0.46, 0.54, 0.65, 0.37, 0.45, ORANGE, top_color=ORANGE_GLOW, style="plain", cast_shadow=False)
    mb.add_box(-0.46, 0.46, -0.68, -0.57, 0.48, 0.54, ORANGE, top_color=ORANGE_GLOW, style="plain", cast_shadow=False)
    for rx in (-0.29, 0.0, 0.29):
        mb.add_box(rx - 0.095, rx + 0.095, -0.54, -0.35, 0.50, 0.58, ORANGE_GLOW, emissive=True, cast_shadow=False)
    for sx in (-0.39, 0.39):
        mb.add_box(sx - 0.14, sx + 0.14, -0.18, 0.26, 0.50, 0.73, STEEL_DARK, top_color=OLIVE, style="metal", cast_shadow=False, seed=43)
        mb.add_cylinder_y(sx, 0.24, 0.86, 0.62, 0.048, STEEL_BRIGHT)
        mb.add_box(sx - 0.065, sx + 0.065, 0.78, 0.90, 0.555, 0.685, ORANGE, top_color=ORANGE_GLOW, style="plain", cast_shadow=False)
    mb.add_box(-0.32, 0.32, -0.36, 0.32, 0.50, 0.90, STEEL_DARK, top_color=(84, 96, 106), style="metal", cast_shadow=False, seed=53)
    mb.add_box(-0.15, 0.15, -0.15, 0.15, 0.90, 1.02, ORANGE, top_color=ORANGE_GLOW, emissive=True, cast_shadow=False)
    mb.add_cylinder_y(0.0, 0.28, 1.18, 0.71, 0.092, STEEL_BRIGHT)
    mb.add_box(-0.13, 0.13, 0.46, 0.74, 0.58, 0.84, STEEL_DARK, top_color=ORANGE, style="metal", cast_shadow=False)
    mb.add_box(-0.13, 0.13, 1.06, 1.24, 0.58, 0.84, STEEL_DARK, top_color=ORANGE_GLOW, style="plain", cast_shadow=False)
    return mb


def build_pickup_crate(is_hp):
    mb = PainterlyMeshBuilder(yaw=math.radians(-45))
    base_col = MED_GREEN if is_hp else ORANGE
    top_col = (94, 224, 128) if is_hp else ORANGE_GLOW
    mb.add_box(-0.40, 0.40, -0.40, 0.40, 0.0, 0.52, STEEL_DARK, top_color=STEEL, style="metal", seed=88)
    mb.add_box(-0.35, 0.35, -0.35, 0.35, 0.07, 0.56, base_col, top_color=top_col, style="metal", cast_shadow=False, seed=89)
    if is_hp:
        mb.add_box(-0.09, 0.09, -0.25, 0.25, 0.56, 0.62, WHITE, emissive=True, cast_shadow=False)
        mb.add_box(-0.25, 0.25, -0.09, 0.09, 0.56, 0.62, WHITE, emissive=True, cast_shadow=False)
    else:
        mb.add_box(-0.17, 0.17, -0.17, 0.17, 0.56, 0.72, CHARCOAL, top_color=STEEL_BRIGHT, style="metal", cast_shadow=False)
        mb.add_box(0.06, 0.18, 0.06, 0.18, 0.72, 0.80, ORANGE_GLOW, emissive=True, cast_shadow=False)
    return mb


# ============================================================
# 2. TRUE 45° ISOMETRIC ARCHITECTURAL RUINS & BATTLEFIELD PROPS
#    (Every wall aligned strictly to ±30° isometric axes!)
# ============================================================

def build_brick_ruin(damage_level):
    """True 45° isometric bombed-out red-brick urban building corner with bright left wall, dark right wall, wall-cap thickness, and broken interior beams."""
    mb = PainterlyMeshBuilder(yaw=math.radians(-45))
    # Concrete urban foundation apron
    mb.add_box(-0.62, 0.62, -0.62, 0.62, 0.0, 0.12, CONCRETE_DARK, top_color=CONCRETE, style="concrete", seed=101)

    if damage_level == 0:
        # Left bright rear brick facade wall (thick masonry cross-section)
        mb.add_box(-0.56, 0.56, 0.26, 0.56, 0.12, 0.96, BRICK_LIT, top_color=CONCRETE, style="brick", seed=102)
        # Right shaded perpendicular brick facade wall
        mb.add_box(-0.56, -0.26, -0.54, 0.30, 0.12, 0.92, BRICK_MID, top_color=CONCRETE, style="brick", seed=103)
        # Jagged blown-out upper masonry parapet battlements
        mb.add_box(-0.54, 0.10, 0.28, 0.54, 0.96, 1.24, BRICK_LIT, top_color=(188, 108, 72), style="brick", seed=104)
        mb.add_box(0.26, 0.54, 0.28, 0.54, 0.96, 1.12, BRICK_MID, top_color=CONCRETE, style="brick", seed=105)
        mb.add_box(-0.54, -0.28, -0.18, 0.28, 0.92, 1.18, BRICK_DARK, top_color=(168, 92, 60), style="brick", seed=106)
        # Low front shattered sill wall
        mb.add_box(0.24, 0.56, -0.52, 0.28, 0.12, 0.48, BRICK_DARK, top_color=CONCRETE_DARK, style="brick", seed=107)
        # Exposed charred interior wooden beams & brick debris
        mb.add_box(-0.24, 0.24, -0.34, 0.22, 0.12, 0.28, WOOD, top_color=(138, 102, 68), style="concrete", cast_shadow=False, seed=108)
        mb.add_sloped_box(-0.20, 0.18, -0.10, 0.28, 0.26, 0.34, 0.58, WOOD, top_color=(142, 104, 70), style="plain", cast_shadow=False)
    elif damage_level == 1:
        mb.add_box(-0.56, 0.46, 0.26, 0.56, 0.12, 0.62, BRICK_MID, top_color=CONCRETE_DARK, style="brick", seed=112)
        mb.add_box(-0.56, -0.26, -0.46, 0.28, 0.12, 0.56, BRICK_DARK, top_color=CONCRETE_DARK, style="brick", seed=113)
        mb.add_box(-0.50, -0.02, 0.28, 0.52, 0.62, 0.78, BRICK_LIT, top_color=BRICK_DARK, style="brick", seed=114)
        mb.add_box(-0.26, 0.34, -0.36, 0.24, 0.12, 0.28, (88, 54, 40), top_color=WOOD, style="concrete", cast_shadow=False)
    else:
        mb.add_box(-0.52, 0.38, 0.20, 0.50, 0.12, 0.34, BRICK_DARK, top_color=BRICK_MID, style="brick", seed=122)
        mb.add_box(-0.50, -0.20, -0.38, 0.24, 0.12, 0.30, BRICK_DARK, top_color=CONCRETE_DARK, style="brick", seed=123)
        mb.add_box(-0.24, 0.30, -0.26, 0.24, 0.12, 0.24, (70, 56, 48), style="concrete", cast_shadow=False)
    return mb


def render_sandbag_painterly(w, h):
    """Curved 45° isometric stacked burlap military sandbags with rounded pillowy volume, weave shading & bold ink."""
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([w * 0.14, h * 0.46, w * 0.94, h * 0.88], fill=(10, 12, 14, 105))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(radius=w * 0.03)))

    bags_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(bags_layer)

    # Stacked along the ±30° isometric corner L-curve (back-to-front painter's order)
    bag_specs = [
        # Bottom tier
        (0.32, 0.46, 0.24, 0.13, -28, (132, 108, 72)),
        (0.54, 0.38, 0.24, 0.13, -28, (144, 118, 80)),
        (0.72, 0.50, 0.23, 0.13,  28, (124, 100, 66)),
        (0.28, 0.62, 0.24, 0.13,  28, (138, 114, 76)),
        (0.50, 0.72, 0.25, 0.14,  28, (148, 122, 82)),
        # Top tier pillows
        (0.42, 0.40, 0.23, 0.12, -28, (176, 148, 102)),
        (0.62, 0.44, 0.22, 0.12,  28, (164, 136, 92)),
        (0.38, 0.56, 0.23, 0.12,  28, (186, 158, 110)),
        (0.56, 0.63, 0.23, 0.12,  28, (172, 144, 98)),
    ]
    for cx, cy, rx, ry, ang_deg, col in bag_specs:
        bw, bh = int(w * rx * 2.4), int(h * ry * 2.6)
        bag = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
        bd = ImageDraw.Draw(bag)
        # Shaded burlap belly
        bd.rounded_rectangle([4, 6, bw - 4, bh - 4], radius=bh // 2, fill=(col[0] - 28, col[1] - 24, col[2] - 18, 255), outline=(26, 22, 18, 235), width=3)
        # Sun-lit upper cushion
        bd.rounded_rectangle([6, 6, bw - 6, int(bh * 0.66)], radius=bh // 3, fill=col + (255,))
        # Bright top burlap highlight ridge
        bd.line([(bw * 0.22, bh * 0.28), (bw * 0.78, bh * 0.28)], fill=(min(255, col[0] + 38), min(255, col[1] + 34), min(255, col[2] + 24), 210), width=3)
        # Tied end seam creases
        bd.line([(bw * 0.14, bh * 0.35), (bw * 0.20, bh * 0.65)], fill=(54, 44, 30, 180), width=2)
        bd.line([(bw * 0.86, bh * 0.35), (bw * 0.80, bh * 0.65)], fill=(54, 44, 30, 180), width=2)
        rot_bag = bag.rotate(ang_deg, resample=Image.Resampling.BICUBIC, expand=True)
        px = int(w * cx - rot_bag.width * 0.5)
        py = int(h * cy - rot_bag.height * 0.5)
        bags_layer.alpha_composite(rot_bag, (px, py))

    bags_layer = apply_variable_ink_outline(bags_layer, thickness=max(3, w // 120))
    img.alpha_composite(bags_layer)
    return img


def build_steel_hedgehog():
    mb = PainterlyMeshBuilder(yaw=math.radians(-45))
    mb.add_box(-0.48, 0.48, -0.11, 0.11, 0.0, 0.20, STEEL_DARK, top_color=STEEL_BRIGHT, style="metal", seed=210)
    mb.add_box(-0.11, 0.11, -0.48, 0.48, 0.0, 0.20, STEEL_DARK, top_color=STEEL_BRIGHT, style="metal", seed=211)
    mb.add_sloped_box(-0.44, 0.44, -0.10, 0.10, 0.08, 0.20, 0.74, STEEL, top_color=STEEL_BRIGHT, style="metal", seed=212)
    mb.add_sloped_box(-0.44, 0.44, -0.10, 0.10, 0.08, 0.74, 0.20, RUST, top_color=STEEL_BRIGHT, style="metal", seed=213)
    mb.add_box(-0.12, 0.12, -0.12, 0.12, 0.0, 0.78, STEEL_DARK, top_color=ORANGE, style="metal", seed=214)
    return mb


def build_hq_bunker(destroyed=False):
    """45° Isometric Reinforced Concrete Command HQ Fortress with Rivets, Golden Eagle Crest, Tactical Flag & Radar Mast."""
    mb = PainterlyMeshBuilder(yaw=math.radians(-45))
    # Wide reinforced concrete base apron
    mb.add_box(-0.66, 0.66, -0.66, 0.66, 0.0, 0.18, CONCRETE_DARK, top_color=CONCRETE, style="concrete", seed=300)
    if destroyed:
        mb.add_box(-0.52, 0.52, -0.52, 0.52, 0.18, 0.46, (54, 42, 36), top_color=(36, 30, 28), style="concrete", seed=301)
        mb.add_box(-0.24, 0.24, -0.24, 0.24, 0.46, 0.58, ORANGE, top_color=ORANGE_GLOW, emissive=True)
    else:
        # Heavy sloped reinforced concrete fortress blockhouse
        mb.add_box(-0.54, 0.54, -0.54, 0.54, 0.18, 0.72, CONCRETE_DARK, top_color=CONCRETE, style="concrete", seed=302)
        # Corner steel reinforcement buttresses
        for sx in (-0.54, 0.40):
            for sy in (-0.54, 0.40):
                mb.add_box(sx, sx + 0.14, sy, sy + 0.14, 0.18, 0.76, STEEL_DARK, top_color=STEEL_BRIGHT, style="metal", cast_shadow=False)
        # Armored firing slits
        mb.add_box(-0.34, 0.34, 0.50, 0.57, 0.46, 0.58, STEEL_DARK, top_color=STEEL, style="metal", cast_shadow=False)
        mb.add_box(0.50, 0.57, -0.34, 0.34, 0.46, 0.58, STEEL_DARK, top_color=STEEL, style="metal", cast_shadow=False)
        # Armored roof deck + Golden Eagle Command Crest
        mb.add_box(-0.44, 0.44, -0.44, 0.44, 0.72, 0.78, OLIVE_DARK, top_color=OLIVE, style="metal", cast_shadow=False, seed=304)
        mb.add_box(-0.30, 0.30, -0.22, 0.22, 0.78, 0.85, GOLD, top_color=(255, 228, 114), style="metal", cast_shadow=False)
        mb.add_box(-0.14, 0.14, -0.34, 0.34, 0.78, 0.87, GOLD, top_color=(255, 238, 146), style="metal", cast_shadow=False)
        # Radar tower pedestal
        mb.add_box(-0.40, -0.24, -0.40, -0.24, 0.78, 1.14, STEEL_DARK, top_color=STEEL_BRIGHT, style="metal", cast_shadow=False)
        # Tactical orange war flag on opposite corner
        mb.add_box(0.28, 0.33, -0.38, -0.33, 0.78, 1.28, STEEL_BRIGHT, style="plain", cast_shadow=False)
        mb.add_box(0.32, 0.56, -0.38, -0.33, 1.04, 1.24, ORANGE, top_color=ORANGE_GLOW, style="plain", cast_shadow=False)
    return mb


def build_oil_barrel_cluster():
    mb = PainterlyMeshBuilder(yaw=math.radians(-45))
    mb.add_box(-0.28, 0.02, -0.22, 0.08, 0.0, 0.44, RUST, top_color=(168, 86, 48), style="metal", seed=401)
    mb.add_box(0.06, 0.34, -0.12, 0.18, 0.0, 0.42, OLIVE_DARK, top_color=OLIVE, style="metal", seed=402)
    mb.add_box(-0.18, 0.14, 0.12, 0.38, 0.0, 0.26, DESERT_DARK, top_color=DESERT, style="metal", seed=403)
    return mb


def render_bush_painterly(w, h):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([w * 0.14, h * 0.46, w * 0.94, h * 0.88], fill=(10, 12, 10, 108))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(radius=w * 0.03)))

    foliage = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(foliage)
    rng = random.Random(612)
    # Layered leafy brushstrokes from dark shaded base to sun-kissed olive crown
    layers = [
        (0.50, 0.62, 0.29, (34, 46, 26)),
        (0.28, 0.56, 0.23, (38, 52, 30)),
        (0.72, 0.58, 0.22, (32, 44, 24)),
        (0.46, 0.50, 0.26, (52, 70, 38)),
        (0.32, 0.44, 0.22, (64, 86, 46)),
        (0.66, 0.46, 0.20, (50, 68, 38)),
        (0.48, 0.37, 0.23, (78, 104, 56)),
        (0.38, 0.31, 0.16, (104, 132, 72)),
        (0.56, 0.34, 0.14, (118, 144, 82)),
    ]
    for cx, cy, r, col in layers:
        d.ellipse([w * (cx - r), h * (cy - r * 0.78), w * (cx + r), h * (cy + r * 0.78)], fill=col + (250,))
        for _ in range(7):
            ox = cx + rng.uniform(-r * 0.65, r * 0.65)
            oy = cy + rng.uniform(-r * 0.48, r * 0.48)
            lr = r * rng.uniform(0.24, 0.42)
            lc = tuple(max(0, min(255, c + rng.randint(-12, 16))) for c in col) + (245,)
            d.ellipse([w * (ox - lr), h * (oy - lr * 0.8), w * (ox + lr), h * (oy + lr * 0.8)], fill=lc)

    foliage = apply_variable_ink_outline(foliage, thickness=max(2, w // 140))
    img.alpha_composite(foliage)
    return img


def render_crater_painterly(w, h):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Outer radial blast soot
    d.ellipse([w * 0.05, h * 0.22, w * 0.95, h * 0.80], fill=(42, 36, 30, 145))
    d.ellipse([w * 0.11, h * 0.26, w * 0.89, h * 0.76], fill=(88, 76, 58, 220))
    d.ellipse([w * 0.18, h * 0.31, w * 0.82, h * 0.71], fill=(46, 38, 32, 235))
    d.ellipse([w * 0.28, h * 0.37, w * 0.72, h * 0.65], fill=(20, 17, 15, 245))
    rng = random.Random(77)
    for _ in range(28):
        ang = rng.uniform(0, math.tau)
        rx = w * 0.5 + math.cos(ang) * w * rng.uniform(0.30, 0.46)
        ry = h * 0.51 + math.sin(ang) * h * rng.uniform(0.16, 0.28)
        sz = rng.uniform(w * 0.014, w * 0.036)
        col = rng.choice([(72, 60, 46, 230), (36, 32, 28, 230), (112, 96, 74, 210)])
        d.ellipse([rx - sz, ry - sz * 0.65, rx + sz, ry + sz * 0.65], fill=col)
    return img.filter(ImageFilter.GaussianBlur(radius=0.8))


def render_rubble_painterly(w, h):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([w * 0.08, h * 0.30, w * 0.92, h * 0.82], fill=(32, 26, 22, 200))
    rng = random.Random(91)
    for _ in range(38):
        x = w * rng.uniform(0.16, 0.84)
        y = h * rng.uniform(0.34, 0.74)
        bw = w * rng.uniform(0.04, 0.10)
        bh = h * rng.uniform(0.028, 0.058)
        col = rng.choice([BRICK_LIT, BRICK_MID, BRICK_DARK, CONCRETE, WOOD, (58, 52, 48)])
        d.rectangle([x - bw, y - bh, x + bw, y + bh], fill=col + (242,), outline=(22, 18, 16, 220), width=2)
    return img


def render_ground_warzone(w, h):
    """Rich weathered warzone earth, gravel pebbles, subtle dirt mottling (seamless tile)."""
    img = Image.new("RGBA", (w, h), (104, 92, 72, 255))
    d = ImageDraw.Draw(img)
    rng = random.Random(555)
    # Mottled painterly dirt patches
    for _ in range(90):
        x = rng.randint(0, w - 1)
        y = rng.randint(0, h - 1)
        rx = rng.randint(14, 48)
        ry = int(rx * 0.62)
        c = rng.choice([
            (92, 81, 63, 120),
            (116, 104, 82, 115),
            (82, 74, 58, 110),
            (96, 92, 68, 95),
        ])
        d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=c)
    img = img.filter(ImageFilter.GaussianBlur(radius=4.5))
    d = ImageDraw.Draw(img)
    # Crisp battlefield gravel, pebbles & debris flecks
    for _ in range(520):
        x = rng.randint(0, w - 1)
        y = rng.randint(0, h - 1)
        rx = rng.randint(2, 6)
        ry = max(2, int(rx * 0.65))
        c = rng.choice([(74, 65, 51, 160), (132, 118, 94, 145), (56, 50, 42, 150)])
        d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=c)
    return img


def render_explosion_frame(w, h, frame):
    """6-frame painterly billowing smoke & fiery blast explosion."""
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = w * 0.5, h * 0.56
    t = frame / 5.0
    outer_r = w * (0.18 + t * 0.28)
    rng = random.Random(850 + frame)

    # Billowing dark battle smoke puffs
    smoke_a = int(215 * (1.0 - t * 0.45))
    for i in range(10):
        ang = i * math.tau / 10.0 + frame * 0.22
        ox = cx + math.cos(ang) * outer_r * 0.58
        oy = cy + math.sin(ang) * outer_r * 0.44 - t * h * 0.12
        sr = outer_r * rng.uniform(0.34, 0.56)
        d.ellipse([ox - sr, oy - sr * 0.85, ox + sr, oy + sr * 0.85], fill=(44, 39, 36, smoke_a))

    # Fiery crimson-orange cloud
    if frame < 5:
        fire_a = int(250 * (1.0 - t * 0.42))
        d.ellipse([cx - outer_r * 0.84, cy - outer_r * 0.78, cx + outer_r * 0.84, cy + outer_r * 0.70], fill=(228, 76, 4, fire_a))
        mid_r = outer_r * 0.62
        d.ellipse([cx - mid_r, cy - mid_r * 0.92, cx + mid_r, cy + mid_r * 0.78], fill=(255, 172, 32, fire_a))
    if frame < 3:
        core_r = outer_r * (0.44 - t * 0.18)
        d.ellipse([cx - core_r, cy - core_r, cx + core_r, cy + core_r], fill=(255, 252, 228, 250))

    return img.filter(ImageFilter.GaussianBlur(radius=w * 0.010))


# ============================================================
# 3. RENDER ALL UPGRADED 1.6x ASSETS
# ============================================================

print("Rendering Painterly 16-Direction 2.5D Isometric Vehicles (1.6x enlarged)...")
for i in range(16):
    yaw = -math.radians(i * 22.5)
    idx_str = f"{i:02d}"

    hull_img = build_player_hull(yaw).render(560, 560, scale=230, center_y_ratio=0.59, outer_ink=4)
    save_multiscale(VEHICLES_DIR, f"player_desert_tank_hull_{idx_str}", 148, 148, hull_img)

    turret_img = build_player_turret(yaw).render(560, 560, scale=230, center_y_ratio=0.59, draw_shadows=False, outer_ink=3)
    save_multiscale(VEHICLES_DIR, f"player_desert_tank_turret_{idx_str}", 148, 148, turret_img)

    scout_img = build_enemy_scout(yaw).render(520, 520, scale=215, center_y_ratio=0.59, outer_ink=4)
    save_multiscale(VEHICLES_DIR, f"enemy_scout_{idx_str}", 134, 134, scout_img)

    med_img = build_enemy_medium(yaw).render(560, 560, scale=228, center_y_ratio=0.59, outer_ink=4)
    save_multiscale(VEHICLES_DIR, f"enemy_medium_{idx_str}", 152, 152, med_img)

    boss_img = build_boss_iron_behemoth(yaw).render(768, 768, scale=248, center_y_ratio=0.59, outer_ink=5)
    save_multiscale(VEHICLES_DIR, f"boss_iron_behemoth_{idx_str}", 264, 264, boss_img)

# Canonical single-file hero references
hero_player = build_player_hull(math.radians(-45)).render(560, 560, scale=230, center_y_ratio=0.59, outer_ink=4)
hero_turret = build_player_turret(math.radians(-45)).render(560, 560, scale=230, center_y_ratio=0.59, draw_shadows=False, outer_ink=3)
hero_player.alpha_composite(hero_turret)
save_multiscale(VEHICLES_DIR, "player_desert_tank", 148, 148, hero_player)
save_multiscale(VEHICLES_DIR, "enemy_scout", 134, 134, build_enemy_scout(math.radians(135)).render(520, 520, scale=215, center_y_ratio=0.59, outer_ink=4))
save_multiscale(VEHICLES_DIR, "enemy_medium", 152, 152, build_enemy_medium(math.radians(135)).render(560, 560, scale=228, center_y_ratio=0.59, outer_ink=4))
save_multiscale(VEHICLES_DIR, "boss_iron_behemoth", 264, 264, build_boss_iron_behemoth(math.radians(135)).render(768, 768, scale=248, center_y_ratio=0.59, outer_ink=5))

# Glowing Supply Crates (1.5x enlarged)
save_multiscale(VEHICLES_DIR, "item_hp_kit", 84, 84, build_pickup_crate(True).render(384, 384, scale=205, center_y_ratio=0.62, outer_ink=4))
save_multiscale(VEHICLES_DIR, "item_bomb_crate", 84, 84, build_pickup_crate(False).render(384, 384, scale=205, center_y_ratio=0.62, outer_ink=4))

print("Rendering Painterly 45° Isometric Architectural Ruins, Props & 6-Frame Explosions...")
save_multiscale(TILES_DIR, "tile_ground", 256, 256, render_ground_warzone(512, 512))
save_multiscale(TILES_DIR, "prop_brick_ruin_full", 176, 176, build_brick_ruin(0).render(560, 560, scale=215, center_y_ratio=0.65, outer_ink=4))
save_multiscale(TILES_DIR, "prop_brick_ruin_damaged", 176, 176, build_brick_ruin(1).render(560, 560, scale=215, center_y_ratio=0.65, outer_ink=4))
save_multiscale(TILES_DIR, "prop_brick_ruin_critical", 176, 176, build_brick_ruin(2).render(560, 560, scale=215, center_y_ratio=0.65, outer_ink=4))
save_multiscale(TILES_DIR, "prop_rubble", 150, 150, render_rubble_painterly(448, 448))
save_multiscale(TILES_DIR, "prop_sandbag", 132, 132, render_sandbag_painterly(448, 448))
save_multiscale(TILES_DIR, "prop_hedgehog", 112, 112, build_steel_hedgehog().render(420, 420, scale=210, center_y_ratio=0.64, outer_ink=4))
save_multiscale(TILES_DIR, "prop_bush", 144, 144, render_bush_painterly(448, 448))
save_multiscale(TILES_DIR, "prop_crater", 128, 128, render_crater_painterly(420, 420))
save_multiscale(TILES_DIR, "prop_barrel", 68, 68, build_oil_barrel_cluster().render(320, 320, scale=215, center_y_ratio=0.64, outer_ink=3))
save_multiscale(TILES_DIR, "prop_hq_bunker", 204, 204, build_hq_bunker(False).render(640, 640, scale=232, center_y_ratio=0.65, outer_ink=5))
save_multiscale(TILES_DIR, "prop_hq_destroyed", 204, 204, build_hq_bunker(True).render(640, 640, scale=232, center_y_ratio=0.65, outer_ink=5))

for f in range(6):
    save_multiscale(TILES_DIR, f"fx_explosion_{f}", 112, 112, render_explosion_frame(384, 384, f))

# Upgraded Painterly 1024x1024 Opaque App Icon
icon = Image.new("RGBA", (1024, 1024), (32, 37, 40, 255))
idraw = ImageDraw.Draw(icon)
for r in range(690, 0, -14):
    t = r / 690.0
    col = (
        int(32 + (70 - 32) * (1 - t)),
        int(37 + (84 - 37) * (1 - t)),
        int(40 + (58 - 40) * (1 - t)),
        255,
    )
    idraw.ellipse([512 - r, 512 - r, 512 + r, 512 + r], fill=col)

# Exact ±30° isometric grid lines
for k in range(-7, 8):
    y_off = 512 + k * 96
    dy = int(1024 * math.tan(math.radians(30.0)))
    idraw.line([(0, y_off + dy // 2), (1024, y_off - dy // 2)], fill=(182, 154, 108, 45), width=3)
    idraw.line([(0, y_off - dy // 2), (1024, y_off + dy // 2)], fill=(182, 154, 108, 45), width=3)

# Riveted tactical corner brackets
for x0, y0, dx, dy in [(52, 52, 1, 1), (972, 52, -1, 1), (52, 972, 1, -1), (972, 972, -1, -1)]:
    idraw.line([(x0, y0), (x0 + dx * 102, y0)], fill=ORANGE + (255,), width=18)
    idraw.line([(x0, y0), (x0, y0 + dy * 102)], fill=ORANGE + (255,), width=18)

hero_icon_hull = build_player_hull(math.radians(-45)).render(960, 960, scale=420, center_y_ratio=0.59, outer_ink=7)
hero_icon_turret = build_player_turret(math.radians(-45)).render(960, 960, scale=420, center_y_ratio=0.59, draw_shadows=False, outer_ink=5)
hero_icon_hull.alpha_composite(hero_icon_turret)
icon.alpha_composite(hero_icon_hull, (32, 32))

rgb_icon = Image.new("RGB", (1024, 1024), (32, 37, 40))
rgb_icon.paste(icon, mask=icon.split()[3])
rgb_icon.save(APPICON_PATH, "PNG")

print("Build #3 Painterly Heavy-Impasto 2.5D Isometric assets generated successfully!")
