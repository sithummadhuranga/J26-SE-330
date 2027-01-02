"""Print sheets for the two-strip reference (strip_layout.json), A4 at exactly true size, 600 dpi.

  strip sheet   cut-out strips: each 17 x 47 mm with two 12 mm black-frame markers 30 mm apart (the 50 mm sticker's frame
                scaled down: frame 10% of the side, no orientation mark); every second strip carries the 10 mm grey patch
                between its markers, so each pair has one. Light-grey cut lines, labels outside the strips, a 100 mm bar.
  target sheet  red shapes of known area (100, 400, 600 and 1000 mm2, counted from the file) with room for a strip on both
                sides, and no marker of their own: the strips are cut out and placed by hand, as on a foot.

Why two separate strips and not one sticker: experiments/2026-12-14_reference_layouts.md and 2026-12-15_independent_strips.md.

    python make_strip_sheets.py --out-dir <folder>    (writes strip_sheet_a4 and target_sheet_a4, .pdf and .png)
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from make_sticker_sheet import A4_MM, DPI, PX_PER_MM, SHAPE_COLOUR, _font, box, px

SPEC = json.loads(Path(__file__).with_name("strip_layout.json").read_text())
CUT_GREY = (190, 190, 190)       # light enough that no dark-frame finder takes a cut line for a frame
LABEL_GREY = (110, 110, 110)
STRIP_COLUMNS, STRIP_ROWS = 8, 4
STRIP_X0, STRIP_PITCH_X = 12.0, 25.0
STRIP_Y0, STRIP_PITCH_Y = 15.0, 59.0


def _scale_bar(d, x, y, font):
    """A 100 mm bar with ticks every 1 mm (2 mm long), 5 mm (4 mm) and 10 mm (6 mm, numbered), as on the sticker sheets."""
    box(d, x, y, x + 100.0, y + 0.6, (0, 0, 0))
    for i in range(101):
        length = 6 if i % 10 == 0 else 4 if i % 5 == 0 else 2
        box(d, x + i - 0.15, y - length, x + i + 0.15, y, (0, 0, 0))
        if i % 10 == 0:
            d.text((px(x + i - 2), px(y + 2)), str(i), fill=(0, 0, 0), font=font)
    d.text((px(x + 103), px(y - 2)), "mm", fill=(0, 0, 0), font=font)
    return {"x": x, "y": y, "length": 100.0}


def draw_strip(d, ox, oy, grey):
    """One strip with its top-left corner at (ox, oy) mm."""
    w, h = SPEC["strip_mm"]
    side, frame = SPEC["marker"]["side_mm"], SPEC["marker"]["frame_mm"]
    line = 0.2
    d.rectangle([px(ox - line), px(oy - line), px(ox + w + line) - 1, px(oy + h + line) - 1], outline=CUT_GREY, width=px(line))
    for cx, cy in SPEC["marker_centres_mm"]:
        x0, y0 = ox + cx - side / 2, oy + cy - side / 2
        box(d, x0, y0, x0 + side, y0 + side, (0, 0, 0))
        box(d, x0 + frame, y0 + frame, x0 + side - frame, y0 + side - frame, (255, 255, 255))
    if grey:
        g = SPEC["grey_patch"]
        (cx, cy), s = g["centre_mm"], g["size_mm"]
        box(d, ox + cx - s / 2, oy + cy - s / 2, ox + cx + s / 2, oy + cy + s / 2, tuple(g["srgb"]))


def build_strip_sheet():
    """Returns (PIL image, info) with every strip's origin (mm) and whether it has the grey patch, and the scale bar."""
    img = Image.new("RGB", (px(A4_MM[0]), px(A4_MM[1])), (255, 255, 255))
    d = ImageDraw.Draw(img)
    font, small = _font(3.0), _font(2.2)
    strips = []
    for r in range(STRIP_ROWS):
        for c in range(STRIP_COLUMNS):
            ox, oy = STRIP_X0 + STRIP_PITCH_X * c, STRIP_Y0 + STRIP_PITCH_Y * r
            grey = c % 2 == 0
            draw_strip(d, ox, oy, grey)
            pair = r * STRIP_COLUMNS // 2 + c // 2 + 1
            d.text((px(ox), px(oy + SPEC["strip_mm"][1] + 1.5)), f"pair {pair} {'A' if grey else 'B'}", fill=LABEL_GREY, font=small)
            strips.append({"origin": (ox, oy), "grey": grey, "pair": pair})
    bar = _scale_bar(d, 15.0, 258.0, font)
    notes = ["PRINT AT 100% (actual size, NOT 'fit to page'), matte paper or matte sticker paper. Check: the bar is exactly 100 mm.",
             "Cut along the light grey lines. Each pair is one strip A (with the grey patch) and one strip B.",
             "Use: one strip at each end of the wound, in line with the limb, not round it. Intact skin, 5-10 mm away. Single use."]
    for i, t in enumerate(notes):
        d.text((px(12), px(272 + 6 * i)), t, fill=(0, 0, 0), font=font)
    return img, {"strips": strips, "bar": bar}


TARGET_X = 85.0                       # shapes are centred on this column; the labels are to the right of the strip room
TARGET_YS = (40.0, 100.0, 160.0, 220.0)
LABEL_X = 150.0


def build_target_sheet():
    """Returns (PIL image, info) with the counted areas (mm2), the shape boxes (mm), the label boxes and the scale bar."""
    img = Image.new("RGB", (px(A4_MM[0]), px(A4_MM[1])), (255, 255, 255))
    d = ImageDraw.Draw(img)
    font = _font(3.0)
    d100, d400 = 2 * math.sqrt(100 / math.pi), 2 * math.sqrt(400 / math.pi)
    shapes = {
        "circle_100": ("ellipse", d100, d100, TARGET_YS[0]),
        "circle_400": ("ellipse", d400, d400, TARGET_YS[1]),
        "triangle_600": ("triangle", 40.0, 30.0, TARGET_YS[2]),
        "rectangle_1000": ("rect", 40.0, 25.0, TARGET_YS[3]),
    }
    boxes = {}
    for name, (kind, w, h, cy) in shapes.items():
        x0, y0, x1, y1 = TARGET_X - w / 2, cy - h / 2, TARGET_X + w / 2, cy + h / 2
        boxes[name] = (x0, y0, x1, y1)
        if kind == "ellipse":
            d.ellipse([px(x0), px(y0), px(x1) - 1, px(y1) - 1], fill=SHAPE_COLOUR)
        elif kind == "rect":
            box(d, x0, y0, x1, y1, SHAPE_COLOUR)
        else:
            d.polygon([(px(x0), px(y0)), (px(x1), px(y0)), (px(x0), px(y1))], fill=SHAPE_COLOUR)
    arr = np.array(img)
    red = (arr[:, :, 0] > 150) & (arr[:, :, 1] < 80) & (arr[:, :, 2] < 80)
    areas = {name: float(red[px(y0 - 2):px(y1 + 2), px(x0 - 2):px(x1 + 2)].sum()) / PX_PER_MM ** 2
             for name, (x0, y0, x1, y1) in boxes.items()}
    label_boxes = []
    for name, (_, _, _, cy) in shapes.items():
        text = f"{name.split('_')[0]}: {areas[name]:.1f} mm2"
        d.text((px(LABEL_X), px(cy - 1.5)), text, fill=(0, 0, 0), font=font)
        bx0, by0, bx1, by1 = d.textbbox((px(LABEL_X), px(cy - 1.5)), text, font=font)
        label_boxes.append((bx0 / PX_PER_MM, by0 / PX_PER_MM, bx1 / PX_PER_MM, by1 / PX_PER_MM))
    bar = _scale_bar(d, 15.0, 258.0, font)
    notes = ["PRINT AT 100% (actual size), matte paper. Check: the bar is exactly 100 mm. Areas are counted from the print file.",
             "Place one strip on each side of a shape (near marker 5-10 mm from the shape), at any angle, and photograph.",
             "Curved test: wrap this sheet round a bottle (about 6 and 9 cm across) with the strips beside a shape."]
    for i, t in enumerate(notes):
        d.text((px(12), px(272 + 6 * i)), t, fill=(0, 0, 0), font=font)
    return img, {"areas": areas, "shape_boxes": boxes, "label_boxes": label_boxes, "bar": bar}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out-dir", required=True)
    a = ap.parse_args(argv)
    out = Path(a.out_dir)
    out.mkdir(parents=True, exist_ok=True)
    for name, (img, info) in (("strip_sheet_a4", build_strip_sheet()), ("target_sheet_a4", build_target_sheet())):
        img.save(out / (name + ".png"), dpi=(DPI, DPI))
        img.save(out / (name + ".pdf"), resolution=float(DPI))
        print("wrote", out / (name + ".pdf"), img.size, "pixels =", round(img.size[0] / PX_PER_MM, 2), "x",
              round(img.size[1] / PX_PER_MM, 2), "mm")
        if "areas" in info:
            print("  shape areas counted from the file:", {k: round(v, 1) for k, v in info["areas"].items()}, "mm2")


if __name__ == "__main__":
    main()
