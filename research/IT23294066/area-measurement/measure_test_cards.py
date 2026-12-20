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
import sticker_finder as STK  # noqa: E402
import strip_finder as SF  # noqa: E402

CONDITIONS = ("flat", "tilted", "pipe_large", "pipe_small")
SUFFIXES = {".jpg", ".jpeg", ".png", ".heic"}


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


def measure(rgb, areas):
    """dict(status, arrangement, nominal, true, measured, error_pct, clipped). status is ok, or what was not found."""
    out = dict(status="ok", arrangement=None, nominal=None, true=None, measured=None, error_pct=None, clipped=None)
    disc = red_disc(rgb)
    if disc is None:
        return out | dict(status="no red disc")
    alpha, centre = ARP.shape_alpha(rgb, disc, clip=False), disc.reshape(-1, 2).mean(axis=0)
    stickers = STK.find_stickers(rgb)
    if stickers:
        near = min(stickers, key=lambda s: np.linalg.norm(s.corners.mean(axis=0) - centre))
        out["arrangement"], measured, corners = "sticker", STK.area_mm2(alpha, near), near.corners
    else:
        strips = SF.pair_strips(SF.find_markers(rgb))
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
    a = ap.parse_args(argv)
    areas, rows = json.loads(Path(a.areas).read_text()), []
    for cond in CONDITIONS:
        for p in sorted(x for x in (Path(a.photos) / cond).rglob("*") if x.suffix.lower() in SUFFIXES):
            rgb = read_rgb(p)
            rows.append(dict(condition=cond, photo=str(p.relative_to(Path(a.photos) / cond)), phone=phone_of(p), width=rgb.shape[1],
                             height=rgb.shape[0])
                        | measure(rgb, areas))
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
