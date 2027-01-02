"""What a curved surface does to the area measured through a flat reference: exact geometry on a cylinder.

A printed card is wrapped round a cylinder (x runs round it, y along its axis) and photographed by the pinhole camera of
reference_layouts.py. Every reference measures through one plane, so a curve makes an error that no finder can avoid.
Three arrangements, all along the axis of the cylinder, `gap` mm from the wound:
  sticker         the 50 mm sticker on one side
  strips_across   a strip on each side, its long side round the curve
  strips_inline   a strip on each side, its long side on the axis through the wound
Plan and predictions for the printed test: experiments/2026-12-20_printed_cards.md.

    python curved_surface.py --out results.json [--trials 400]
"""
import argparse
import json
import math
import sys
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import reference_layouts as RL  # noqa: E402

GAP_MM = 7.0
ARRANGEMENTS = ("sticker", "strips_across", "strips_inline")
AREAS = (100.0, 400.0, 1000.0)
DIAMETERS = (None, 90.0, 63.0)              # None = flat; mm
EDGE_SHIFT, CORNER_NOISE = (-0.08, 0.14), 0.1   # px: the finder's edge shift shared by a photo (mean, sd; measured on
                                                # rendered photos, experiment 3c) and an assumed independent corner noise


def arrangement(name, area_mm2, gap=GAP_MM):
    """The pieces (tuples of markers, mm) of an arrangement; the wound centre is the origin, y the axis of the cylinder."""
    edge = RL.radius_for_area(area_mm2) + gap
    if name == "sticker":
        return ((RL.Marker((0.0, edge + 25.0), 50.0),),)
    if name == "strips_across":
        return tuple(tuple(RL.Marker((dx, s * (edge + 6.0)), 12.0) for dx in (-15.0, 15.0)) for s in (-1, 1))
    if name == "strips_inline":
        return tuple(tuple(RL.Marker((0.0, s * (edge + d)), 12.0) for d in (6.0, 36.0)) for s in (-1, 1))
    raise ValueError(f"unknown arrangement {name!r}")


def _tilt(tilt_deg, direction_deg):
    t, d = math.radians(tilt_deg), math.radians(direction_deg)
    a = np.array([-math.sin(d), math.cos(d), 0.0])
    k = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + math.sin(t) * k + (1 - math.cos(t)) * k @ k


def project(points_mm, diameter, tilt_deg=0.0, direction_deg=0.0, px_per_mm=10.0):
    """Photo positions of points on the card (mm, unrolled) and whether every one of them faces the camera."""
    x, y = points_mm[:, 0], points_mm[:, 1]
    turn, dist = _tilt(tilt_deg, direction_deg), RL.FOCAL_PX / px_per_mm
    if diameter is None:
        p, normal = np.c_[x, y, 0 * x], np.tile([0.0, 0.0, -1.0], (len(x), 1))
    else:
        r = diameter / 2
        p, normal = np.c_[r * np.sin(x / r), y, r * (1 - np.cos(x / r))], np.c_[np.sin(x / r), 0 * x, -np.cos(x / r)]
    q = p @ turn.T + (0, 0, dist)
    seen = bool(np.all(np.sum((normal @ turn.T) * q, axis=1) < 0))
    return np.c_[RL.FOCAL_PX * q[:, 0] / q[:, 2] + RL.IMAGE_W / 2, RL.FOCAL_PX * q[:, 1] / q[:, 2] + RL.IMAGE_H / 2], seen


def photograph(card_lin, card_ppm, diameter, tilt_deg=0.0, direction_deg=0.0, px_per_mm=10.0, around=(0.2, 0.2, 0.2)):
    """Photo (linear light, float32) of a card picture (linear light, its centre at the origin) lying flat or wrapped."""
    turn, dist = _tilt(tilt_deg, direction_deg), RL.FOCAL_PX / px_per_mm
    u, v = np.meshgrid(np.arange(RL.IMAGE_W), np.arange(RL.IMAGE_H))
    ray = np.stack([(u - RL.IMAGE_W / 2) / RL.FOCAL_PX, (v - RL.IMAGE_H / 2) / RL.FOCAL_PX, np.ones(u.shape)], -1) @ turn
    eye = -turn.T @ (0, 0, dist)
    if diameter is None:
        s = -eye[2] / ray[..., 2]
        x = eye[0] + s * ray[..., 0]
    else:
        r = diameter / 2
        a, b = ray[..., 0] ** 2 + ray[..., 2] ** 2, eye[0] * ray[..., 0] + (eye[2] - r) * ray[..., 2]
        disc = b * b - a * (eye[0] ** 2 + (eye[2] - r) ** 2 - r * r)
        s = np.where(disc > 0, (-b - np.sqrt(np.maximum(disc, 0))) / a, np.nan)
        x = r * np.arctan2(eye[0] + s * ray[..., 0], r - eye[2] - s * ray[..., 2])
    y = eye[1] + s * ray[..., 1]
    h, w = card_lin.shape[:2]
    to_px = lambda mm, n: np.nan_to_num(mm * card_ppm + (n - 1) / 2, nan=-1e6).astype(np.float32)
    return cv2.remap(card_lin, to_px(x, w), to_px(y, h), cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=around)


def errors_pct(name, area_mm2, diameter, trials, rng, max_tilt=25.0, finder_error=True):
    """Signed area errors (%); nan where part of the reference or the wound is turned away from the camera."""
    quads = [np.concatenate([m.corners() for m in p]) for p in arrangement(name, area_mm2)]
    local = [q - q.mean(axis=0) for q in quads]
    wound = RL.wound_outline(area_mm2, 180)
    out = np.full(trials, np.nan)
    for i in range(trials):
        tilt, direction, shift = rng.uniform(0, max_tilt), rng.uniform(0, 360), rng.normal(*EDGE_SHIFT)
        noise = [rng.normal(0, CORNER_NOISE, q.shape) for q in quads]
        seen = [project(q, diameter, tilt, direction) for q in quads]
        outline, ok = project(wound, diameter, tilt, direction)
        if not (ok and all(s for _, s in seen)):
            continue
        found = []
        for (c, _), n in zip(seen, noise):
            if finder_error:
                m = c.reshape(-1, 4, 2)
                mid, side = m.mean(1, keepdims=True), np.linalg.norm(m - np.roll(m, -1, 1), axis=2).mean(1)[:, None, None]
                c = (mid + (m - mid) * (1 + 2 * shift / side)).reshape(-1, 2) + n
            found.append(c)
        out[i] = 100 * (RL.measured_area_mm2(RL.fit_pieces(local, found).h, outline) / RL.polygon_area(wound) - 1)
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", required=True)
    ap.add_argument("--trials", type=int, default=400)
    ap.add_argument("--seed", type=int, default=0)
    a = ap.parse_args(argv)
    rows = []
    print("signed mean / 95th percentile |area error| %, camera tilt 0-25 degrees, " + ", ".join(ARRANGEMENTS))
    for ia, area in enumerate(AREAS):
        for idx, d in enumerate(DIAMETERS):
            line = []
            for k, name in enumerate(ARRANGEMENTS):
                e = errors_pct(name, area, d, a.trials, np.random.default_rng([a.seed, ia, idx, k]))
                rows.append(dict(arrangement=name, area_mm2=area, diameter_mm=d, hidden=int(np.isnan(e).sum()),
                                 mean=float(np.nanmean(e)), p95_abs=float(np.nanpercentile(np.abs(e), 95))))
                line.append(f"{rows[-1]['mean']:+7.2f} / {rows[-1]['p95_abs']:5.2f}")
            print(f"  {area:5.0f} mm2  {'flat' if d is None else f'{d:.0f} mm':>6}   " + "   ".join(line))
    Path(a.out).write_text(json.dumps(dict(trials=a.trials, seed=a.seed, gap_mm=GAP_MM, rows=rows), indent=1) + "\n")


if __name__ == "__main__":
    main()
