"""Device consistency of the grey-patch marker correction on real photos of the printed test cards.

Every card of CV's area test (research/IT23294066/area-measurement/make_test_cards.py) carries the same printed brown
("skin") and salmon disc ("wound"). After a good correction two phones should read them the same. For each photo with a
sticker: find it with CV's sticker finder (dark_factor 0.7, CV's revised setting for frames printed as dark grey), estimate
gains from the grey patch (marker.estimate_gains), and read the median Lab of the brown card 3-12 mm outside the sticker
and of the disc, raw and corrected. The report compares the two phones (CIEDE2000 between phone means) and the spread
around each phone's mean.

    python scripts/sticker_photo_check.py measure --photos DIR --out rows.json
    python scripts/sticker_photo_check.py report  --rows rows.json

DIR holds <phone>/<position>/*.jpg (position: flat, tilted, tilted_steep, pipe_large, pipe_small). Photos without a
sticker (the strip cards) and bent stickers the finder cannot straighten are skipped and counted.
The marker reference is still the stand-in one, so all numbers are relative.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "src"))
sys.path.insert(0, str(HERE.parents[2] / "IT23294066" / "area-measurement"))
from colorimetric.marker import apply_gains, estimate_gains  # noqa: E402
import sticker_finder as STK  # noqa: E402

DARK_FACTOR = 0.7          # CV's REVISED_DARK_FACTOR (measure_test_cards.py)
PPM = 4.0                  # rectified card plane, px per mm
WINDOW_MM = (-70, 120)     # plane window around the sticker's top-left corner
BROWN_RING_MM = (3, 12)    # distance from the sticker square
DISC_MIN_A = 15            # a* of the disc (the card is about 6)
DISC_MAX_DIST_MM = 25      # the disc sits next to the sticker on every card
POSITIONS = ("flat", "tilted", "tilted_steep", "pipe_large", "pipe_small")


def median_lab(rgb_pixels: np.ndarray) -> list[float]:
    px = np.median(rgb_pixels.reshape(-1, 3), axis=0).reshape(1, 1, 3).astype(np.uint8)
    L, a, b = cv2.cvtColor(px, cv2.COLOR_RGB2LAB)[0, 0].astype(float)
    return [L * 100 / 255, a - 128, b - 128]


def regions(rgb: np.ndarray, sticker) -> dict | None:
    """Pixels of the brown card around the sticker and of the disc, taken in the rectified card plane."""
    lo, hi = WINDOW_MM
    side = STK.SIDE_MM
    T = np.array([[1 / PPM, 0, lo], [0, 1 / PPM, lo], [0, 0, 1]])
    size = (int((hi - lo) * PPM),) * 2
    plane = cv2.warpPerspective(rgb, sticker.h_mm_to_px @ T, size, flags=cv2.INTER_AREA | cv2.WARP_INVERSE_MAP)
    lab = cv2.cvtColor(plane, cv2.COLOR_RGB2LAB).astype(float)
    yy, xx = np.mgrid[0:size[1], 0:size[0]]
    xm, ym = xx / PPM + lo, yy / PPM + lo
    dist = np.hypot(np.maximum(np.maximum(-xm, xm - side), 0), np.maximum(np.maximum(-ym, ym - side), 0))

    red = ((lab[..., 1] - 128 > DISC_MIN_A) & (lab[..., 0] > 80)).astype(np.uint8)
    red = cv2.morphologyEx(red, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
    n, lbl, stats, cent = cv2.connectedComponentsWithStats(red)
    disc, best = None, 0
    for i in range(1, n):
        _, _, w, h, area = stats[i]
        fill = area / (math.pi * w * h / 4 + 1e-9)
        cx, cy = cent[i] / PPM + lo
        d = math.hypot(max(-cx, cx - side, 0), max(-cy, cy - side, 0))
        if area > 60 and 0.8 < fill < 1.15 and 0.6 < w / h < 1.6 and d < DISC_MAX_DIST_MM and area > best:
            disc, best = i, area
    if disc is None:
        return None
    dmask = (lbl == disc).astype(np.uint8)
    core = cv2.erode(dmask, np.ones((7, 7), np.uint8)).astype(bool)
    ring = (dist > BROWN_RING_MM[0]) & (dist < BROWN_RING_MM[1]) & (plane.sum(axis=2) > 0)
    ring &= ~cv2.dilate(dmask, np.ones((25, 25), np.uint8)).astype(bool)
    ring_lab = lab[ring]
    keep = np.linalg.norm(ring_lab - np.median(ring_lab, axis=0), axis=1) < 12  # the card's brown, not cloth showing through
    brown = plane[ring][keep]
    if core.sum() < 30 or len(brown) < 200:
        return None
    return {"brown": brown, "disc": plane[core]}


def measure(photos: Path) -> list[dict]:
    rows = []
    for f in sorted(p for p in photos.rglob("*") if p.suffix.lower() in (".jpg", ".jpeg")):
        row = {"file": f.name, "phone": f.parts[-3], "position": f.parts[-2], "sticker": False, "measured": False}
        rgb = cv2.cvtColor(cv2.imread(str(f)), cv2.COLOR_BGR2RGB)
        found = STK._scan(rgb, STK.SIDE_MM, 1600, 0.5, 0.5, dark_factor=DARK_FACTOR)[0]
        if found:
            res = estimate_gains(found[0].crop)
            row.update(sticker=True, marker_used=res.used, marker_code=res.code, reference_source=res.reference_source)
            reg = regions(rgb, found[0]) if res.used else None
            if reg is not None:
                row.update(measured=True, gains=res.gains.tolist())
                for name, px in reg.items():
                    row[f"{name}_raw"] = median_lab(px)
                    row[f"{name}_cor"] = median_lab(apply_gains(px.reshape(-1, 1, 3), res.gains))
        rows.append(row)
        print(f"{row['phone']:14s} {row['position']:13s} {f.name:34s} "
              f"{'measured' if row['measured'] else ('sticker' if row['sticker'] else '-')}", flush=True)
    return rows


def de2000(lab1, lab2) -> float:
    L1, a1, b1 = lab1
    L2, a2, b2 = lab2
    cb = (math.hypot(a1, b1) + math.hypot(a2, b2)) / 2
    g = 0.5 * (1 - math.sqrt(cb ** 7 / (cb ** 7 + 25 ** 7)))
    a1p, a2p = (1 + g) * a1, (1 + g) * a2
    c1, c2 = math.hypot(a1p, b1), math.hypot(a2p, b2)
    h1, h2 = math.degrees(math.atan2(b1, a1p)) % 360, math.degrees(math.atan2(b2, a2p)) % 360
    dh = 0.0 if c1 * c2 == 0 else (h2 - h1 - 360 if h2 - h1 > 180 else h2 - h1 + 360 if h2 - h1 < -180 else h2 - h1)
    dH = 2 * math.sqrt(c1 * c2) * math.sin(math.radians(dh / 2))
    lb, cbp = (L1 + L2) / 2, (c1 + c2) / 2
    hb = h1 + h2 if c1 * c2 == 0 else ((h1 + h2) / 2 if abs(h1 - h2) <= 180 else (h1 + h2 + 360) / 2)
    t = (1 - 0.17 * math.cos(math.radians(hb - 30)) + 0.24 * math.cos(math.radians(2 * hb))
         + 0.32 * math.cos(math.radians(3 * hb + 6)) - 0.20 * math.cos(math.radians(4 * hb - 63)))
    rc = 2 * math.sqrt(cbp ** 7 / (cbp ** 7 + 25 ** 7))
    rt = -math.sin(math.radians(60 * math.exp(-((hb - 275) / 25) ** 2))) * rc
    sl = 1 + 0.015 * (lb - 50) ** 2 / math.sqrt(20 + (lb - 50) ** 2)
    sc, sh = 1 + 0.045 * cbp, 1 + 0.015 * cbp * t
    x, y, z = (L2 - L1) / sl, (c2 - c1) / sc, dH / sh
    return math.sqrt(x * x + y * y + z * z + rt * y * z)


def report(rows: list[dict]) -> dict:
    done = [r for r in rows if r["measured"]]
    phones = sorted({r["phone"] for r in done})
    out = {"photos": len(rows), "with_sticker": sum(r["sticker"] for r in rows), "measured": len(done),
           "measured_by_phone": {p: sum(r["phone"] == p for r in done) for p in phones},
           "measured_by_position": {p: sum(r["position"] == p for r in done) for p in POSITIONS}}
    print(f"{out['photos']} photos, {out['with_sticker']} with a sticker found, {out['measured']} measured "
          f"{out['measured_by_phone']}")
    for target in ("brown", "disc"):
        print(f"\n{target}")
        for kind in ("raw", "cor"):
            means = {p: np.mean([r[f"{target}_{kind}"] for r in done if r["phone"] == p], axis=0) for p in phones}
            within = {p: float(np.median([de2000(r[f"{target}_{kind}"], means[p]) for r in done if r["phone"] == p]))
                      for p in phones}
            between = de2000(*means.values()) if len(phones) == 2 else float("nan")
            out[f"{target}_{kind}"] = {"phone_means_lab": {p: np.round(m, 2).tolist() for p, m in means.items()},
                                       "between_phones_de2000": round(between, 2),
                                       "within_phone_median_de2000": {p: round(v, 2) for p, v in within.items()}}
            print(f"  {kind}: between phones {between:.1f}  within " +
                  "  ".join(f"{p} {v:.1f}" for p, v in within.items()) +
                  "  means " + "  ".join(f"{p} {np.round(m, 1).tolist()}" for p, m in means.items()))
        for pos in POSITIONS:
            sub = [r for r in done if r["position"] == pos]
            if len(sub) < 2:
                continue
            spread = {}
            for kind in ("raw", "cor"):
                m = np.mean([r[f"{target}_{kind}"] for r in sub], axis=0)
                spread[kind] = round(float(np.median([de2000(r[f"{target}_{kind}"], m) for r in sub])), 2)
            out.setdefault(f"{target}_by_position", {})[pos] = {"n": len(sub), **spread}
            print(f"    {pos:13s} n={len(sub):2d}  spread raw {spread['raw']:.1f}  corrected {spread['cor']:.1f}")
    gains = {p: np.round(np.median([r["gains"] for r in done if r["phone"] == p], axis=0), 3).tolist() for p in phones}
    out["median_gains_rgb"] = gains
    print("\nmedian gains (R, G, B):", gains)
    return out


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    m = sub.add_parser("measure")
    m.add_argument("--photos", type=Path, required=True)
    m.add_argument("--out", type=Path, required=True)
    r = sub.add_parser("report")
    r.add_argument("--rows", type=Path, required=True)
    r.add_argument("--out", type=Path, help="write the summary as JSON")
    args = ap.parse_args(argv)
    if args.cmd == "measure":
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(measure(args.photos), indent=1))
        print("wrote", args.out)
    else:
        summary = report(json.loads(args.rows.read_text()))
        if args.out:
            args.out.write_text(json.dumps(summary, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
