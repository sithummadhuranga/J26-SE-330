"""Finds the two-strip reference (strip_layout.json) in a photo and measures areas on the skin through it.

Steps
  1. Markers: dark square frames with a white inside, found on a shrunken copy of the photo and refined on the full-size
     photo with the 50 mm sticker's tested steps (sticker_finder: dark mask, hole-share check, quadrilateral, edge-line fit,
     half-light sub-pixel corners). The 12 mm marker has the sticker's proportions (frame 10% of the side), so those steps
     apply unchanged; only the size limits differ.
  2. Strips: two markers belong to one strip when, measured in millimetres through the first marker's own homography, the
     second lies 30 mm away along one of the first marker's edge axes (a strip is rigid and straight). A pixel-distance
     test is not enough: across a small wound the two strips' markers can be about 37 mm apart, close to 30 mm in pixels.
  3. Corner order: within a strip the corners are listed by one rule that only uses geometry (start at the corner nearest
     the other marker whose clockwise neighbour is the other near corner), so the photo and the printed strip are listed
     the same way without any identity mark. A strip is symmetric under a half turn, so it does not matter which marker
     is called first.
  4. Fit: reference_layouts.fit_pieces with one piece per strip: the strips were placed by hand, so their places relative
     to each other are unknown and are fitted together with the plane's homography.

Limits: the strips must lie flat in the wound's plane, the photo must not be mirrored (a front camera), and the area is
the area on that plane (not the surface of a curved foot). See experiments/2026-12-15_independent_strips.md.

    python strip_finder.py <photo>
"""
import argparse
import json
import math
import sys
from dataclasses import dataclass
from pathlib import Path
from types import SimpleNamespace

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import reference_layouts as RL  # noqa: E402
import sticker_finder as STK  # noqa: E402

SPEC = json.loads(Path(__file__).with_name("strip_layout.json").read_text())
SIDE_MM = float(SPEC["marker"]["side_mm"])
FRAME_MM = float(SPEC["marker"]["frame_mm"])
SPACING_MM = float(SPEC["spacing_mm"])
MIN_SIDE_SHARE = 0.006        # smallest marker side, as a share of the search image's long side (12 mm at ~2 px/mm)
MAX_SIDE_SHARE = 0.2          # largest: a marker filling a fifth of the photo is far closer than any wound photo
PAIR_TOLERANCE_MM = 4.0       # a partner must lie within this of 30 mm away on an edge axis (measured from each marker)
LOCAL_WINDOW_SHARE = 0.03     # darkness is judged against the mean of a window about one marker wide (see _dark_mask)
# Share of a marker's dark outline taken by its hole. Printed: 0.64. sticker_finder accepts 0.5-0.8, set for a frame about 30
# px wide in the search picture; the 12 mm marker's frame is 5-7 px wide there, blur thins it and the hole looks larger: on
# 600 markers in rendered development photos (seed 1) the share was 0.714-0.863, above 0.80 for 12% of them on dark skin,
# and a 0.5-0.8 band lost markers mostly on dark skin (experiments/2026-12-15_rendered_references.md). The lower limit
# stays 0.5 (false shapes in 60 real wound photos without a sticker reached 0.39); the upper leaves room above 0.863. A
# stray hollow square that passes is kept out of the strips by the pairing geometry (pair_strips).
HOLE_SHARE = (0.5, 0.92)

if abs(FRAME_MM / SIDE_MM - STK.FRAME_MM / STK.SIDE_MM) > 1e-9:
    raise ImportError("the strip marker must keep the sticker's frame proportion: sticker_finder's edge fit assumes it")


@dataclass(frozen=True)
class Marker:
    corners: np.ndarray       # 4 x 2 photo pixels, clockwise

    @property
    def side_px(self):
        return float(np.linalg.norm(self.corners - np.roll(self.corners, -1, axis=0), axis=1).mean())

    @property
    def centre(self):
        """Where the diagonals cross: the true centre of the square under perspective (the corner mean is not)."""
        p0, p1, p2, p3 = self.corners
        a = np.array([p2 - p0, p1 - p3]).T
        s = np.linalg.solve(a, p1 - p0)
        return p0 + s[0] * (p2 - p0)


@dataclass(frozen=True)
class Strip:
    markers: tuple            # (Marker, Marker)
    corners: np.ndarray       # 8 x 2 photo pixels in canonical order (canonical_corners)


def _clockwise(q):
    c = q.mean(axis=0)
    return q[np.argsort(np.arctan2(q[:, 1] - c[1], q[:, 0] - c[0]))]   # increasing angle with y down = clockwise


def _from_near_side(q, other_centre):
    """A marker's corners, clockwise, starting at the corner nearest the other marker whose clockwise neighbour is the other
    near corner."""
    q = _clockwise(np.asarray(q, float))
    i, j = np.argsort(np.linalg.norm(q - other_centre, axis=1))[:2]
    start = i if (i + 1) % 4 == j else j
    return np.roll(q, -start, axis=0)


def canonical_corners(qa, qb):
    """The eight corners of a strip's two markers in one order fixed by geometry alone (see the module docstring)."""
    return np.concatenate([_from_near_side(qa, np.mean(qb, axis=0)), _from_near_side(qb, np.mean(qa, axis=0))])


def strip_local_corners():
    """The printed strip's eight marker corners in canonical order, in mm relative to their centroid."""
    quads = []
    for cx, cy in SPEC["marker_centres_mm"]:
        h = SIDE_MM / 2
        quads.append(np.array([[cx - h, cy - h], [cx + h, cy - h], [cx + h, cy + h], [cx - h, cy + h]]))
    c = canonical_corners(*quads)
    return c - c.mean(axis=0)


def _dark_mask(gray, factor=0.5):
    """Dark pixels: darker than `factor` (half) of the mean of a window about one marker wide, and below 140. sticker_finder uses a window
    an eighth of the picture wide; on dark skin that mean is pulled down by the skin, so only the core of a thin 12 mm
    frame counted as dark, its white inside looked too large and the marker was rejected (rendered test: 2 of 4 found at
    skin grey 60). With a window about one marker wide the level is set by the strip's own white margin and inside, which
    is the same on every skin."""
    k = max(15, int(LOCAL_WINDOW_SHARE * max(gray.shape)) | 1)
    local = cv2.blur(gray.astype(np.float32), (k, k))
    dark = (gray.astype(np.float32) < factor * local) & (gray < 140)
    return cv2.morphologyEx(dark.astype(np.uint8) * 255, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))


def _hole_share_ok(cs, hier, i):
    """Whether the biggest hole of outline i takes a share of its area inside HOLE_SHARE."""
    outer = cv2.contourArea(cs[i])
    best, k = 0.0, hier[0][i][2]
    while k != -1:
        best = max(best, cv2.contourArea(cs[k]))
        k = hier[0][k][0]
    return outer > 0 and HOLE_SHARE[0] <= best / outer <= HOLE_SHARE[1]


def find_markers(rgb, max_dim=2400, dark_factor=0.5):
    """Every strip marker in an RGB photo (uint8), refined to sub-pixel corners on the full-size photo."""
    h, w = rgb.shape[:2]
    s = min(1.0, max_dim / max(h, w))
    gray = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    small = cv2.resize(gray, None, fx=s, fy=s, interpolation=cv2.INTER_AREA) if s < 1 else gray
    dark = _dark_mask(cv2.GaussianBlur(small, (3, 3), 0), dark_factor)
    cs, hier = cv2.findContours(dark, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
    if hier is None:
        return []
    min_side, max_side = MIN_SIDE_SHARE * max(small.shape), MAX_SIDE_SHARE * max(small.shape)
    out = []
    for i, c in enumerate(cs):
        if hier[0][i][3] != -1 or hier[0][i][2] == -1:
            continue                                     # only outer outlines that have a hole
        if not min_side ** 2 <= cv2.contourArea(c) <= max_side ** 2 or not _hole_share_ok(cs, hier, i):
            continue
        q = STK._quad(c, min_side)
        if q is None:
            continue
        q = STK._order_clockwise(q / s)
        out.append(Marker(_clockwise(STK._refine(gray, q, dark_factor))))
    return out


def _offset_mm(a, b):
    """Where marker b's centre lies in marker a's own millimetre frame (origin at a's centre, axes along a's edges)."""
    sq = np.array([[0, 0], [SIDE_MM, 0], [SIDE_MM, SIDE_MM], [0, SIDE_MM]], float) - SIDE_MM / 2
    h = RL.fit_homography(sq, a.corners)
    return RL.apply(np.linalg.inv(h), b.centre[None, :])[0]


def _pair_error_mm(a, b):
    """How far b is from where a strip partner of a must be (30 mm along an edge axis), and the same seen from b."""
    worst = 0.0
    for p, q in ((a, b), (b, a)):
        x, y = np.abs(_offset_mm(p, q))
        along, across = max(x, y), min(x, y)
        worst = max(worst, math.hypot(along - SPACING_MM, across))
    return worst


def pair_strips(markers):
    """Group markers into strips, best-fitting pairs first, each marker used once."""
    cands = []
    for i in range(len(markers)):
        for j in range(i + 1, len(markers)):
            a, b = markers[i], markers[j]
            if max(a.side_px, b.side_px) > 1.6 * min(a.side_px, b.side_px):
                continue
            err = _pair_error_mm(a, b)
            if err <= PAIR_TOLERANCE_MM:
                cands.append((err, i, j))
    used, strips = set(), []
    for _, i, j in sorted(cands):
        if i in used or j in used:
            continue
        used |= {i, j}
        strips.append(Strip((markers[i], markers[j]), canonical_corners(markers[i].corners, markers[j].corners)))
    return strips


def fit_strips(strips):
    """Homography from the first strip's printed frame (mm) to the photo, with every strip's place fitted (fit_pieces)."""
    if not strips:
        raise ValueError("no strip to measure with")
    local = strip_local_corners()
    return RL.fit_pieces([local] * len(strips), [s.corners for s in strips])


def area_mm2(mask, fit, res=0.1):
    """Area of a photo mask on the skin plane, in mm2, through the fitted homography (sticker_finder.area_mm2's method)."""
    return STK.area_mm2(mask, SimpleNamespace(h_mm_to_px=fit.h), res)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("photo")
    a = ap.parse_args(argv)
    rgb = cv2.cvtColor(cv2.imread(a.photo), cv2.COLOR_BGR2RGB)
    markers = find_markers(rgb)
    strips = pair_strips(markers)
    print(f"{len(markers)} markers, {len(strips)} strips")
    if strips:
        fit = fit_strips(strips)
        print(f"fit converged: {fit.converged}, corner rms {fit.rms_px:.2f} px")


if __name__ == "__main__":
    main()
