"""Measure photos of the printed test cards (make_test_cards.py): one row per photo.

Nothing has to be typed in for a photo: the reference tells which arrangement the card has, and the red disc's size which of
the three areas it is (they differ by a factor of 2.5 or more). The folder says how the card was lying.

    python measure_test_cards.py --photos <folder with flat/ tilted/ pipe_large/ pipe_small/> --areas card_areas.json --out results.csv
"""
import argparse
import csv
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import area_real_photo as ARP  # noqa: E402
import curved_surface as CS  # noqa: E402
import reference_layouts as RL  # noqa: E402
import sticker_finder as STK  # noqa: E402
import strip_finder as SF  # noqa: E402

CONDITIONS = ("flat", "tilted", "pipe_large", "pipe_small")
SUFFIXES = {".jpg", ".jpeg", ".png", ".heic"}
# The revised pipeline (--revised), chosen on the extra steep photos after the planned one failed on the first real photos
# (experiments/2026-12-20_printed_cards.md, Afterwards). One phone shows the printed black as a grey (about 80 of 255, the
# other about 48), so "darker than half of its surroundings" lost the frames; the saturation limit lost the pale red disc.
REVISED_DARK_FACTOR = 0.7
DISC_REDNESS = 0.12          # linear R - (G+B)/2: printed disc 0.2-0.34 in the steep photos, card colour 0.02


def read_rgb(path):
    """An RGB photo; iPhone HEIC files are converted with macOS's own sips."""
    if path.suffix.lower() == ".heic":
        with tempfile.TemporaryDirectory() as d:
            jpg = Path(d) / "photo.jpg"
            subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "100", str(path), "--out", str(jpg)],
                           check=True, capture_output=True)
            img = cv2.imread(str(jpg))
    else:
        img = cv2.imread(str(path))
    if img is None:
        raise ValueError(f"cannot read {path}")
    return cv2.cvtColor(img, cv2.COLOR_BGR2RGB)


def phone_of(path):
    """Camera model from the photo's metadata (macOS sips), or 'unknown'."""
    r = subprocess.run(["sips", "-g", "model", str(path)], capture_output=True, text=True)
    model = r.stdout.rsplit("model:", 1)[-1].strip() if "model:" in r.stdout else ""
    return model if model and model != "<nil>" else "unknown"


def red_disc(rgb):
    """Outline of the largest red shape, or None."""
    cs, _ = cv2.findContours(ARP.red_shapes(rgb), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    best = max(cs, key=cv2.contourArea, default=None)
    return best if best is not None and cv2.contourArea(best) >= 2000 else None


def disc_beside(rgb, reference_corners):
    """The revised disc rule: of the round red shapes, the one nearest the reference (the card carries both, side by side);
    a red patch of the background is ragged or far away. Returns its outline, or None."""
    lin = ARP._linear(rgb)
    red = ((lin[..., 0] - 0.5 * (lin[..., 1] + lin[..., 2])) > DISC_REDNESS).astype(np.uint8)
    cs, _ = cv2.findContours(cv2.morphologyEx(red, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8)), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    round_ones = []
    for c in cs:
        area = cv2.contourArea(c)
        if area < 2000 or len(c) < 5 or area < 0.95 * cv2.contourArea(cv2.convexHull(c)):
            continue
        (_, _), (w, h), _ = cv2.fitEllipse(c)
        if 0.93 < area / (np.pi * w * h / 4) < 1.07:          # a disc seen at an angle, or round a pipe, stays near an ellipse
            round_ones.append(c)
    at = reference_corners.mean(axis=0)
    return min(round_ones, key=lambda c: np.linalg.norm(c.reshape(-1, 2).mean(axis=0) - at), default=None)


def disc_in_layout(rgb, stickers, strips):
    """The layout disc rule (--layout): the disc is where the card's design puts it, centred 11 mm beyond the sticker's top edge
    or midway between the two strips, and its edge is half-way between its own redness and the card's. No fixed redness limit,
    so a pale disc is not lost. Returns its outline, or None."""
    if stickers:
        h = stickers[0].h_mm_to_px
        seed, card = RL.apply(h, np.array([[25.0, -11.0]]))[0], RL.apply(h, np.array([[-10.0, 25.0], [60.0, 25.0]]))
    else:
        mid = [s.corners.mean(axis=0) for s in strips]
        along = (strips[0].markers[1].centre - strips[0].markers[0].centre) / 30 * 15          # 15 mm, along the strip
        seed = (mid[0] + mid[1]) / 2
        card = np.array([p + k * np.array([-along[1], along[0]]) for p in mid for k in (-1, 1)])
    lin = ARP._linear(rgb)
    red = cv2.GaussianBlur(lin[..., 0] - 0.5 * (lin[..., 1] + lin[..., 2]), (0, 0), 2)
    (rows, cols), r = red.shape, 12
    inside = [p for p in card if r <= int(p[0]) < cols - r and r <= int(p[1]) < rows - r]
    if not inside or not (r <= int(seed[0]) < cols - r and r <= int(seed[1]) < rows - r):
        return None

    def redness(p):
        x, y = int(p[0]), int(p[1])
        return float(np.median(red[y - r:y + r + 1, x - r:x + r + 1]))

    disc, paper = redness(seed), float(np.median([redness(p) for p in inside]))
    _, labels = cv2.connectedComponents((red > (disc + paper) / 2).astype(np.uint8))
    label = labels[int(seed[1]), int(seed[0])]
    if disc <= paper or label == 0:
        return None
    cs, _ = cv2.findContours((labels == label).astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    best = max(cs, key=cv2.contourArea)
    return best if cv2.contourArea(best) >= 2000 else None


def measure(rgb, areas, revised=False, layout=False):
    """dict(status, arrangement, nominal, true, measured, error_pct, clipped). status is ok, or what was not found.
    revised=False is the pipeline fixed before the photos; revised=True finds the reference first, with the darker-grey
    threshold, and takes the round red shape nearest to it; layout=True finds it the same way and looks for the disc where the
    card's design puts it."""
    out = dict(status="ok", arrangement=None, nominal=None, true=None, measured=None, error_pct=None, clipped=None)
    factor = REVISED_DARK_FACTOR if revised or layout else 0.5
    stickers = STK.find_stickers(rgb, dark_factor=factor)
    strips = [] if stickers else SF.pair_strips(SF.find_markers(rgb, dark_factor=factor))
    if revised or layout:
        if not stickers and len(strips) != 2:
            return out | dict(status=f"{len(strips)} of 2 strips, no sticker")
        stickers = stickers[:1] if layout else stickers
        disc = (disc_in_layout(rgb, stickers, strips) if layout
                else disc_beside(rgb, np.concatenate([x.corners for x in (stickers[:1] or strips)])))
    else:
        disc = red_disc(rgb)
    if disc is None:
        return out | dict(status="no red disc")
    alpha, centre = ARP.shape_alpha(rgb, disc, clip=False), disc.reshape(-1, 2).mean(axis=0)
    if stickers:
        near = min(stickers, key=lambda s: np.linalg.norm(s.corners.mean(axis=0) - centre))
        out["arrangement"], measured, corners = "sticker", STK.area_mm2(alpha, near), near.corners
    else:
        if len(strips) != 2:
            return out | dict(status=f"{len(strips)} of 2 strips, no sticker")
        fit = SF.fit_strips(strips)
        if not fit.converged:
            return out | dict(status="the strip fit did not converge")
        out["arrangement"] = "strips_inline"
        measured, corners = SF.area_mm2(alpha, fit), np.concatenate([s.corners for s in strips])
    nominal = min(CS.AREAS, key=lambda a: abs(np.log(measured / a)))
    true = areas[f"{out['arrangement']}_{nominal:.0f}"]
    x0, y0 = np.maximum(corners.min(axis=0).astype(int), 0)
    x1, y1 = corners.max(axis=0).astype(int)
    clipped = float(np.mean(rgb[y0:y1, x0:x1].min(axis=2) >= 254))     # share of burnt-out white round the reference
    return out | dict(nominal=nominal, true=true, measured=measured, error_pct=100 * (measured / true - 1), clipped=clipped)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--photos", required=True)
    ap.add_argument("--areas", required=True)
    ap.add_argument("--out", required=True)
    how = ap.add_mutually_exclusive_group()
    how.add_argument("--revised", action="store_true", help="the pipeline revised after the planned one failed (see the plan)")
    how.add_argument("--layout", action="store_true", help="the third, post hoc one: the disc is looked for where the card has it")
    a = ap.parse_args(argv)
    areas, rows = json.loads(Path(a.areas).read_text()), []
    for cond in CONDITIONS:
        for p in sorted(x for x in (Path(a.photos) / cond).rglob("*") if x.suffix.lower() in SUFFIXES):
            rgb = read_rgb(p)
            rows.append(dict(condition=cond, photo=str(p.relative_to(Path(a.photos) / cond)), phone=phone_of(p), width=rgb.shape[1],
                             height=rgb.shape[0])
                        | measure(rgb, areas, a.revised, a.layout))
            r = rows[-1]
            print(f"{cond:10s} {r['photo']:30s} {r['status'] if r['status'] != 'ok' else f'''{r['arrangement']:14s} {r['nominal']:5.0f} mm2  {r['error_pct']:+6.2f}%'''}", flush=True)
    if not rows:
        raise SystemExit(f"no photos in {a.photos}/{{{','.join(CONDITIONS)}}}")
    with open(a.out, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)


if __name__ == "__main__":
    main()
