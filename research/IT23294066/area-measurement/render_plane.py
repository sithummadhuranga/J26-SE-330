"""Renders simulated phone photos of a flat patch of skin with a round wound and printed references lying on it: the two
strips (strip_layout.json) and/or the 50 mm sticker (marker_layout.json). Used by the finder tests and by
verify_references_rendered.py; nothing here is measured, the truth is known by construction.

The plane is drawn at PLANE_PPM pixels per mm, then photographed through reference_layouts.camera_homography (pinhole,
4000 x 3000, 69 degree field of view) with the wound centre on the optical axis. Blur, exposure, white balance and
resampling are done in linear light (a lens mixes light, not display values; blurring display values moved the found
frame edges about 0.9 px outwards in a test), then the photo is encoded to sRGB with noise and optional JPEG.
"""
import json
import math
from dataclasses import dataclass, field
from pathlib import Path

import cv2
import numpy as np

import reference_layouts as RL
from area_simulation import lin_srgb, srgb_lin
from make_sticker_sheet import COLOURS

STRIP = json.loads(Path(__file__).with_name("strip_layout.json").read_text())
STICKER = json.loads(Path(__file__).with_name("marker_layout.json").read_text())
PLANE_PPM = 20.0
PLANE_MM = (200.0, 150.0)
CENTRE = (100.0, 75.0)                 # the wound centre on the plane (mm)
WHITE, BLACK = (245, 245, 245), (10, 10, 10)
SKINS = {"light": (205, 160, 135), "medium": (150, 105, 80), "dark": (75, 55, 48)}   # dark = the colour component's skin_b


def _rot(deg):
    a = math.radians(deg)
    return np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])


def _square(cx, cy, side):
    h = side / 2
    return np.array([[cx - h, cy - h], [cx + h, cy - h], [cx + h, cy + h], [cx - h, cy + h]], float)


def _box(x0, y0, x1, y1):
    return np.array([[x0, y0], [x1, y0], [x1, y1], [x0, y1]], float)


@dataclass
class Scene:
    """What lies on the plane: polygons (mm) to fill in order, and the true outer corners of every marker (mm)."""
    polys: list = field(default_factory=list)
    marker_quads: list = field(default_factory=list)

    def fill(self, poly, colour):
        self.polys.append((np.asarray(poly, float), colour))


def add_strip(scene, centre_mm, angle_deg, grey):
    """A strip with its centre and long-axis angle on the plane (0 = long side vertical)."""
    w, h = STRIP["strip_mm"]
    r, c = _rot(angle_deg), np.asarray(centre_mm, float)
    place = lambda p: (p - (w / 2, h / 2)) @ r.T + c
    side, frame = STRIP["marker"]["side_mm"], STRIP["marker"]["frame_mm"]
    scene.fill(place(_box(0, 0, w, h)), WHITE)
    for mx, my in STRIP["marker_centres_mm"]:
        outer = place(_square(mx, my, side))
        scene.fill(outer, BLACK)
        scene.fill(place(_square(mx, my, side - 2 * frame)), WHITE)
        scene.marker_quads.append(outer)
    if grey:
        g = STRIP["grey_patch"]
        scene.fill(place(_square(*g["centre_mm"], g["size_mm"])), tuple(g["srgb"]))


STICKER_MARGIN_MM = 5.0   # the sticker sheets leave 10 mm between stickers, so a sticker cut in the middle keeps 5 mm


def add_sticker(scene, centre_mm, angle_deg, margin_mm=STICKER_MARGIN_MM):
    """The 50 mm sticker (frame, orientation square, patches), cut with a white margin, centred and turned on the plane.
    The margin matters: sticker_finder's edge fit reads the brightness outside the frame up to 0.8 frame widths (4 mm)
    away, so with a 2.5 mm margin dark skin pulled the found corners up to 1.5 px inwards in a test (area +2%)."""
    s, f = float(STICKER["side_mm"]), float(STICKER["frame_mm"])
    r, c = _rot(angle_deg), np.asarray(centre_mm, float)
    place = lambda p: (p - (s / 2, s / 2)) @ r.T + c
    scene.fill(place(_box(-margin_mm, -margin_mm, s + margin_mm, s + margin_mm)), WHITE)
    outer = place(_box(0, 0, s, s))
    scene.fill(outer, BLACK)
    scene.fill(place(_box(f, f, s - f, s - f)), WHITE)
    sq = STICKER["orientation_square"]
    scene.fill(place(_box(sq["x"][0], sq["y"][0], sq["x"][1], sq["y"][1])), BLACK)
    for p in STICKER["patches"]:
        (cx, cy), size = p["centre"], p["size"]
        scene.fill(place(_square(cx, cy, size)), COLOURS[p["name"]])
    scene.marker_quads.append(outer)


def coverage(poly, shape):
    """How much of each pixel a convex polygon covers (0 to 1), as (array over the polygon's bounding box, (x0, y0)).
    Pixel centres lie on whole numbers. Computed from the signed distance to the edges, so the drawn shape has the
    polygon's own area. cv2.fillPoly is not used: it also paints the boundary pixels, so every edge came out 0.45 px
    (LINE_8) to 0.68 px (LINE_AA) too far out, +0.85% on a 400 mm2 wound mask."""
    p = np.asarray(poly, float)
    edge = np.roll(p, -1, axis=0) - p
    turn = edge[:, 0] * np.roll(edge, -1, axis=0)[:, 1] - edge[:, 1] * np.roll(edge, -1, axis=0)[:, 0]
    if not (np.all(turn >= 0) or np.all(turn <= 0)):
        raise ValueError("only convex polygons can be drawn")
    sign = 1.0 if turn.sum() > 0 else -1.0
    x0, y0 = np.maximum(np.floor(p.min(axis=0)).astype(int) - 1, 0)
    x1, y1 = np.minimum(np.ceil(p.max(axis=0)).astype(int) + 2, (shape[1], shape[0]))
    if x1 <= x0 or y1 <= y0:
        return np.zeros((0, 0), np.float32), (int(x0), int(y0))
    xs, ys = np.arange(x0, x1, dtype=np.float32), np.arange(y0, y1, dtype=np.float32)[:, None]
    inside = np.full((y1 - y0, x1 - x0), np.inf, np.float32)      # distance to the nearest edge line, positive inside
    for (px, py), (dx, dy) in zip(p, edge):
        n = math.hypot(dx, dy)
        np.minimum(inside, ((ys - py) * (sign * dx / n) - (xs - px) * (sign * dy / n)).astype(np.float32), out=inside)
    return np.clip(inside + 0.5, 0.0, 1.0), (int(x0), int(y0))


@dataclass(frozen=True)
class Photo:
    rgb: np.ndarray               # 3000 x 4000 x 3 uint8
    wound_mask: np.ndarray        # 3000 x 4000 bool, the wound's true outline in the photo
    wound_area_mm2: float         # its true area on the plane
    marker_quads_px: list         # the true outer corners of every marker in the photo
    plane_to_photo: np.ndarray    # 3x3, plane mm -> photo px


def render(scene, skin_rgb, wound_area_mm2=400.0, tilt_deg=0.0, direction_deg=0.0, px_per_mm=10.0, gain=1.0,
           white_balance=(1.0, 1.0, 1.0), blur_px=0.8, noise=2.0, jpeg_quality=None, seed=0):
    light = lambda rgb: srgb_lin(np.asarray(rgb, np.float32) / 255.0).astype(np.float32)
    lin = np.empty((int(PLANE_MM[1] * PLANE_PPM), int(PLANE_MM[0] * PLANE_PPM), 3), np.float32)
    lin[:] = light(skin_rgb)
    a = np.linspace(0, 2 * math.pi, 720, endpoint=False)
    rad = RL.radius_for_area(wound_area_mm2)
    wound = np.c_[CENTRE[0] + rad * np.cos(a), CENTRE[1] + rad * np.sin(a)]
    for poly, colour in [(wound, (150, 30, 40))] + scene.polys:
        cov, (x0, y0) = coverage(poly * PLANE_PPM, lin.shape)
        part = lin[y0:y0 + cov.shape[0], x0:x0 + cov.shape[1]]
        part += cov[..., None] * (light(colour) - part)
    to_canvas = np.diag([PLANE_PPM, PLANE_PPM, 1.0])
    cam = RL.camera_homography(tilt_deg, direction_deg, px_per_mm) @ np.array([[1, 0, -CENTRE[0]], [0, 1, -CENTRE[1]], [0, 0, 1]])
    lin = cv2.GaussianBlur(lin, (0, 0), 0.5 * PLANE_PPM / px_per_mm)                    # no aliasing when shrinking
    bg = tuple(float(v) for v in light(skin_rgb))
    lin = cv2.warpPerspective(lin, cam @ np.linalg.inv(to_canvas), (RL.IMAGE_W, RL.IMAGE_H), flags=cv2.INTER_LINEAR,
                              borderMode=cv2.BORDER_CONSTANT, borderValue=bg)
    lin = lin * (gain * np.asarray(white_balance, np.float32))
    if blur_px > 0:
        lin = cv2.GaussianBlur(lin, (0, 0), blur_px)
    img = lin_srgb(np.clip(lin, 0, 1)) * 255.0
    img = np.clip(img + np.random.default_rng(seed).normal(0, noise, img.shape), 0, 255).astype(np.uint8)
    if jpeg_quality is not None:
        ok, enc = cv2.imencode(".jpg", cv2.cvtColor(img, cv2.COLOR_RGB2BGR), [cv2.IMWRITE_JPEG_QUALITY, int(jpeg_quality)])
        img = cv2.cvtColor(cv2.imdecode(enc, cv2.IMREAD_COLOR), cv2.COLOR_BGR2RGB)
    mask = np.zeros((RL.IMAGE_H, RL.IMAGE_W), bool)                  # the pixels whose centre lies inside the outline
    cov, (x0, y0) = coverage(RL.apply(cam, wound), mask.shape)
    mask[y0:y0 + cov.shape[0], x0:x0 + cov.shape[1]] = cov >= 0.5
    return Photo(img, mask, RL.polygon_area(wound), [RL.apply(cam, q) for q in scene.marker_quads], cam)
