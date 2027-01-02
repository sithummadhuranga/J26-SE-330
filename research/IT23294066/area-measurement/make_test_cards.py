"""Six test cards for the printed area test (experiments/2026-12-20_printed_cards.md): red discs of 100, 400 and 1000 mm2 on
dark skin colour, each with the 50 mm sticker or with two strips in line with the axis (curved_surface.arrangement).
Shape and references are printed on one card, so nothing has to be placed by hand. A4, 600 dpi, true size, four to a page.

    python make_test_cards.py --out-dir <folder>       (writes test_cards_a4.pdf and card_areas.json)
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

import curved_surface as CS
import reference_layouts as RL
from make_sticker_sheet import A4_MM, COLOURS, DPI, LAYOUT, PX_PER_MM, SHAPE_COLOUR, _font, px, sticker
from make_strip_sheets import SPEC, _scale_bar, draw_strip

CARD_MM = (A4_MM[0] / 2, A4_MM[1] / 2)
INSET_MM, STICKER_MARGIN_MM = 3.0, 5.0
SKIN = COLOURS["skin_b"]
TESTED = ("sticker", "strips_inline")
CARDS = tuple((name, area) for area in CS.AREAS for name in TESTED)


def _printed(kind, grey=False):
    """The sticker or a strip with its white margin, as a picture."""
    m = STICKER_MARGIN_MM
    w, h = (50 + 2 * m, 50 + 2 * m) if kind == "sticker" else SPEC["strip_mm"]
    img = Image.new("RGB", (px(w), px(h)), (255, 255, 255))
    if kind == "sticker":
        sticker(ImageDraw.Draw(img), m, m, json.loads(LAYOUT.read_text()))
    else:
        draw_strip(ImageDraw.Draw(img), 0, 0, grey)
    return img


def build_card(name, area_mm2):
    """(PIL image, red area in mm2 counted from the picture). The axis of the cylinder runs top to bottom."""
    img = Image.new("RGB", (px(CARD_MM[0]), px(CARD_MM[1])), (255, 255, 255))
    d = ImageDraw.Draw(img)
    d.rectangle([px(INSET_MM), px(INSET_MM), img.width - px(INSET_MM), img.height - px(INSET_MM)], fill=SKIN)
    pieces = CS.arrangement(name, area_mm2)
    corners = np.concatenate([m.corners() for p in pieces for m in p])
    r = RL.radius_for_area(area_mm2)
    lo, hi = min(corners[:, 1].min(), -r), max(corners[:, 1].max(), r)
    ox, oy = CARD_MM[0] / 2, CARD_MM[1] / 2 - (lo + hi) / 2                        # wound centre; the whole group is centred
    for k, piece in enumerate(pieces):
        c = np.mean([m.centre for m in piece], axis=0)
        part = _printed("sticker" if name == "sticker" else "strip", grey=k == 0)
        img.paste(part, (round((ox + c[0]) * PX_PER_MM - part.width / 2), round((oy + c[1]) * PX_PER_MM - part.height / 2)))
    d.ellipse([px(ox - r), px(oy - r), px(ox + r) - 1, px(oy + r) - 1], fill=SHAPE_COLOUR)
    a = np.array(img)
    red = (a[..., 0] > 150) & (a[..., 1] < 80) & (a[..., 2] < 80)
    d.text((px(6), px(6)), f"{area_mm2:.0f} {name.replace('_', ' ')}", fill=(150, 125, 112), font=_font(2.5))
    return img, float(red.sum()) / PX_PER_MM ** 2


def build_pages():
    """(pages, counted areas). Four cards to a page; the seventh place holds the scale bar and the instructions."""
    cards = [build_card(*c) for c in CARDS]
    info = Image.new("RGB", (2 * cards[0][0].width, cards[0][0].height), (255, 255, 255))      # the last row of page 2
    d = ImageDraw.Draw(info)
    _scale_bar(d, 30.0, 30.0, _font(2.2))             # well inside the paper: printers leave the edge blank
    for i, t in enumerate(("Print at 100% (actual size), colour, matte paper.", "The bar above must be exactly 100 mm.", "Cut the cards apart along the white borders.",
                           "Pipes: wrap the card so that its long side", "runs along the pipe, tight and without folds.")):
        d.text((px(30), px(45 + 6 * i)), t, fill=(0, 0, 0), font=_font(3.2))
    tiles, pages = [c[0] for c in cards] + [info], []
    for k in range(0, len(tiles), 4):
        page = Image.new("RGB", (px(A4_MM[0]), px(A4_MM[1])), (255, 255, 255))
        for j, tile in enumerate(tiles[k:k + 4]):
            page.paste(tile, ((j % 2) * tile.width, (j // 2) * tile.height))
        pages.append(page)
    return pages, {f"{n}_{a:.0f}": c[1] for (n, a), c in zip(CARDS, cards)}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out-dir", required=True)
    a = ap.parse_args(argv)
    out = Path(a.out_dir)
    out.mkdir(parents=True, exist_ok=True)
    pages, areas = build_pages()
    pages[0].save(out / "test_cards_a4.pdf", resolution=float(DPI), save_all=True, append_images=pages[1:])
    (out / "card_areas.json").write_text(json.dumps(areas, indent=1) + "\n")
    print(f"wrote {out / 'test_cards_a4.pdf'}: {len(pages)} pages, {len(areas)} cards, {math.ceil(pages[0].width / PX_PER_MM)} x "
          f"{math.ceil(pages[0].height / PX_PER_MM)} mm")


if __name__ == "__main__":
    main()
