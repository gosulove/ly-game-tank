#!/usr/bin/env python3
"""
8-Direction Realistic Desert Assault Tank Slicer & Muzzle Calibrator (Build #7).

Reads the 2x4 8-direction player tank master sheet:
  Top row (L->R):    player_tank_n, player_tank_ne, player_tank_e, player_tank_se
  Bottom row (L->R): player_tank_s, player_tank_sw, player_tank_w, player_tank_nw

Features:
  - Flood-Fill + Soft Alpha Matting + RGB decontamination removing #1E242B slate background
  - Preserves silky translucent Ambient Occlusion (AO) contact shadow underneath tracks
  - UNIFIED scale factor across all 8 poses so the tank NEVER pops larger/smaller while turning
  - Exports crisp @1x / @2x / @3x PNGs into GameAssets/Vehicles/
  - Also keeps legacy player_desert_tank_hull_00..15 synced to the 8 real poses
  - Generates a QA sheet showing all 8 poses over battlefield dirt + checkerboard with
    calibrated dual-30mm muzzle tip crosshairs overlaid for pixel-accurate verification.
"""

import argparse
import math
import os
from PIL import Image, ImageDraw, ImageFilter

# Reuse proven matte_sprite, trim_to_alpha, save_retina_set from extract_concept_sprites
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from extract_concept_sprites import matte_sprite, trim_to_alpha, save_retina_set

DEFAULT_8DIR_SHEET = "/home/antigravity/upload/9f016941-61f1-4d98-b624-23b894b20b5f/Gemini_Generated_Image_ae39dcd930e065a5.jpeg"

# Exact generous crop boxes around the 2x4 grid on the 1024x768 master sheet
GRID_SPECS = [
    # (asset_name, dir_key, crop_box)
    ("player_tank_n",  "N",  (24,  76,  244, 344)),
    ("player_tank_ne", "NE", (246, 84,  520, 344)),
    ("player_tank_e",  "E",  (514, 96,  772, 330)),
    ("player_tank_se", "SE", (766, 88, 1024, 344)),
    ("player_tank_s",  "S",  (24, 444,  244, 704)),
    ("player_tank_sw", "SW", (246, 434, 524, 704)),
    ("player_tank_w",  "W",  (514, 444, 784, 686)),
    ("player_tank_nw", "NW", (770, 444, 1024, 704)),
]

# Calibrated dual-30mm muzzle tip offsets in SpriteKit local point coordinates
# (+X right, +Y UP, center=(0,0) on a 148x148 pt sprite) for each of the 8 directions:
# (left_barrel_pt, right_barrel_pt)
MUZZLE_OFFSETS_PT = {
    "N":  ((-6.0,  49.0), (-1.5,  49.0)),
    "NE": ((36.0,  44.5), (41.5,  40.5)),
    "E":  ((56.0,  15.5), (56.0,  10.5)),
    "SE": ((46.0,  -5.0), (41.5,  -9.5)),
    "S":  (( 2.0, -21.5), (-3.5, -21.5)),
    "SW": ((-41.5, -9.5), (-46.5, -5.0)),
    "W":  ((-59.0, 12.5), (-59.0, 17.0)),
    "NW": ((-44.0, 38.5), (-39.0, 43.0)),
}


def fit_uniform_square(im: Image.Image, canvas_px: int, uniform_scale: float, y_bias: float = 0.0) -> Image.Image:
    """Places trimmed RGBA tank onto a square canvas using a UNIFIED scale across all 8 angles."""
    trimmed = trim_to_alpha(im, pad=2, alpha_thresh=16)
    tw, th = trimmed.size
    nw = max(1, int(round(tw * uniform_scale)))
    nh = max(1, int(round(th * uniform_scale)))
    resized = trimmed.resize((nw, nh), Image.LANCZOS)
    rgb = resized.convert("RGB").filter(ImageFilter.UnsharpMask(radius=0.85, percent=50, threshold=3))
    r, g, b = rgb.split()
    a = resized.split()[3]
    crisp = Image.merge("RGBA", (r, g, b, a))

    canvas = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
    ox = (canvas_px - nw) // 2
    oy = int((canvas_px - nh) // 2 + canvas_px * y_bias)
    canvas.paste(crisp, (ox, oy), crisp)
    return canvas


def main():
    parser = argparse.ArgumentParser(description="Extract 8-direction realistic player tank sprites")
    parser.add_argument("--sheet", default=DEFAULT_8DIR_SHEET, help="Path to 2x4 8-direction tank master sheet")
    parser.add_argument("--out", default="GameAssets/Vehicles", help="Output Vehicles directory")
    parser.add_argument("--qa-sheet", default="", help="Optional path to save visual QA + muzzle calibration PNG")
    args = parser.parse_args()

    sheet = Image.open(args.sheet).convert("RGB")
    os.makedirs(args.out, exist_ok=True)

    pt_size = (148, 148)
    canvas_3x = pt_size[0] * 3  # 444x444 px

    # Step 1: Matte all 8 sprites cleanly and measure maximum raw span for unified scaling
    matted_list = []
    max_raw_span = 1
    for name, key, box in GRID_SPECS:
        crop = sheet.crop(box)
        raw = matte_sprite(crop, mode="standard", clear_holes=False, bg_tol=15.0, preserve_shadow=True)
        tr = trim_to_alpha(raw, pad=2, alpha_thresh=16)
        max_raw_span = max(max_raw_span, tr.width, tr.height)
        matted_list.append((name, key, raw, tr.size))

    # Single unified scale across all 8 directions so tank hull stays 100% consistent in world size!
    uniform_scale = (canvas_3x * 0.90) / float(max_raw_span)
    print(f"Unified 8-dir scale: {uniform_scale:.4f} (max_raw_span={max_raw_span}px -> canvas={canvas_3x}px)")

    poses_by_key = {}
    for name, key, raw, raw_sz in matted_list:
        im3x = fit_uniform_square(raw, canvas_3x, uniform_scale, y_bias=0.01)
        save_retina_set(im3x, args.out, name, pt_size)
        poses_by_key[key] = im3x
        print(f"  Exported {name} ({key}): raw={raw_sz[0]}x{raw_sz[1]} -> {pt_size[0]}x{pt_size[1]}pt (@1x/@2x/@3x)")

    # Keep player_desert_tank and 16-dir hull indices synced to the 8 true poses so zero legacy fallback breaks
    save_retina_set(poses_by_key["SW"], args.out, "player_desert_tank", pt_size)
    dir16_to_dir8 = [
        "N",  "N",  "NE", "NE",
        "E",  "E",  "SE", "SE",
        "S",  "S",  "SW", "SW",
        "W",  "W",  "NW", "NW",
    ]
    for idx, k in enumerate(dir16_to_dir8):
        save_retina_set(poses_by_key[k], args.out, f"player_desert_tank_hull_{idx:02d}", pt_size)

    if args.qa_sheet:
        cols, rows, cell = 4, 2, 260
        qa = Image.new("RGB", (cols * cell, rows * cell), (130, 118, 96))
        draw = ImageDraw.Draw(qa)
        g_tile = Image.open("GameAssets/Tiles/tile_ground@2x.png").convert("RGB").resize((cell, cell), Image.LANCZOS)

        for idx, (name, key, _, _) in enumerate(matted_list):
            c = idx % cols
            r = idx // cols
            ox, oy = c * cell, r * cell
            qa.paste(g_tile, (ox, oy))
            for cy in range(0, cell, 16):
                for cx in range(cell // 2, cell, 16):
                    col = (210, 210, 210) if ((cx // 16 + cy // 16) % 2 == 0) else (176, 176, 176)
                    draw.rectangle([ox + cx, oy + cy, ox + min(cell, cx + 16), oy + min(cell, cy + 16)], fill=col)

            # Render sprite at fixed 222x222 preview scale (1.5x of 148pt!)
            prev_sz = 222
            prev = poses_by_key[key].resize((prev_sz, prev_sz), Image.LANCZOS)
            px = ox + (cell - prev_sz) // 2
            py = oy + (cell - prev_sz - 20) // 2
            qa.paste(prev, (px, py), prev)

            # Draw calibrated dual-barrel muzzle tip crosshairs (SpriteKit +Y UP -> PIL +Y DOWN!)
            pt_to_prev = prev_sz / 148.0
            center_x = px + prev_sz * 0.5
            center_y = py + prev_sz * 0.5
            left_pt, right_pt = MUZZLE_OFFSETS_PT[key]
            for (mx, my), col in [(left_pt, (255, 45, 45)), (right_pt, (0, 235, 255))]:
                sx = center_x + mx * pt_to_prev
                sy = center_y - my * pt_to_prev
                draw.ellipse([sx - 4, sy - 4, sx + 4, sy + 4], outline=col, width=2)
                draw.line([sx - 8, sy, sx + 8, sy], fill=col, width=1)
                draw.line([sx, sy - 8, sx, sy + 8], fill=col, width=1)

            draw.rectangle([ox, oy + cell - 22, ox + cell, oy + cell], fill=(22, 26, 30))
            draw.text((ox + 8, oy + cell - 17), f"{name} ({key})", fill=(240, 232, 212))

        os.makedirs(os.path.dirname(args.qa_sheet) or ".", exist_ok=True)
        qa.save(args.qa_sheet, "PNG")
        print(f"Saved 8-direction QA & muzzle calibration sheet to {args.qa_sheet}")


if __name__ == "__main__":
    main()
